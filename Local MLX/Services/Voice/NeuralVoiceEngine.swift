import Foundation
import HuggingFace
import MLX
import MLXAudioCore
@preconcurrency import MLXAudioSTT
@preconcurrency import MLXAudioTTS

/// Carries a loaded voice into the task that uses it. Access is serialized by `NeuralVoiceEngine`.
private nonisolated struct VoiceBox: @unchecked Sendable {
    private let model: any SpeechGenerationModel

    init(_ model: any SpeechGenerationModel) {
        self.model = model
    }

    func samples(for text: String, speaker: String?, language: String?) async throws -> (samples: [Float], sampleRate: Double) {
        nonisolated(unsafe) let model = model
        let audio = try await model.generate(text: text, voice: speaker, refAudio: nil, refText: nil, language: language)
        return (audio.asArray(Float.self), Double(model.sampleRate))
    }
}

nonisolated enum NeuralVoiceError: LocalizedError {
    case modelNotInstalled
    case unsupportedDevice

    var errorDescription: String? {
        switch self {
        case .modelNotInstalled: localizedString("This voice model is no longer installed.")
        case .unsupportedDevice: LocalChatEngineError.unsupportedDevice.errorDescription
        }
    }
}

/// Owns the loaded speech models. One at a time per kind, so memory stays predictable.
actor NeuralVoiceEngine {
    static let shared = NeuralVoiceEngine()
    /// Written once a model is fully downloaded. Using a model without it would download it again.
    static let installedMarkerName = ".installed"

    private var voice: (id: String, model: any SpeechGenerationModel)?
    private var transcriber: (id: String, model: any STTGenerationModel)?
    private var queue: Task<Void, Never>?

    /// Downloads (when missing) and loads a model from its own folder.
    func prepare(_ model: VoiceModel, directory: URL) async throws {
        switch model.kind {
        case .voice:
            // A first short synthesis also fetches the assets some voices load lazily. A voice with
            // one speaker per language needs one per language, so nothing is fetched while reading.
            if model.speakers.isEmpty {
                _ = try await render("Hello.", with: model, directory: directory, language: "English", speaker: model.speaker)
            } else {
                for (code, speaker) in model.speakers.sorted(by: { $0.key < $1.key }) {
                    let text = VoiceModelCatalog.greetings[code] ?? "Hello."
                    _ = try await render(text, with: model, directory: directory, language: nil, speaker: speaker)
                }
            }
        case .dictation:
            _ = try await loadTranscriber(model, directory: directory)
        }
    }

    /// Returns mono samples and their sample rate. Only installed models are used.
    func synthesize(
        _ text: String,
        with model: VoiceModel,
        directory: URL,
        language: String?,
        speaker: String? = nil
    ) async throws -> (samples: [Float], sampleRate: Double) {
        try requireInstalled(in: directory)
        return try await render(text, with: model, directory: directory, language: language, speaker: speaker ?? model.speaker)
    }

    private func requireInstalled(in directory: URL) throws {
        guard FileManager.default.fileExists(atPath: directory.appending(path: Self.installedMarkerName).path) else {
            throw NeuralVoiceError.modelNotInstalled
        }
    }

    private func render(
        _ text: String,
        with model: VoiceModel,
        directory: URL,
        language: String?,
        speaker: String?
    ) async throws -> (samples: [Float], sampleRate: Double) {
        let loaded: any SpeechGenerationModel
        if let voice, voice.id == model.id {
            loaded = voice.model
        } else {
            guard MLXDeviceGate.hasMetalDevice else { throw NeuralVoiceError.unsupportedDevice }
            voice = nil
            loaded = try await TTS.loadModel(modelRepo: model.repository, cache: HubCache(cacheDirectory: directory))
            voice = (model.id, loaded)
        }
        // Syntheses are queued: the actor is reentrant and a model must not be used twice at once.
        let box = VoiceBox(loaded)
        let previous = queue
        let job = Task {
            await previous?.value
            try Task.checkCancellation()
            return try await box.samples(for: text, speaker: speaker, language: language)
        }
        queue = Task { _ = await job.result }
        return try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
    }

    /// Transcribes 16 kHz mono samples.
    func transcribe(_ samples: [Float], with model: VoiceModel, directory: URL, languageCode: String?) async throws -> String {
        try requireInstalled(in: directory)
        let loaded = try await loadTranscriber(model, directory: directory)
        var parameters = loaded.defaultGenerationParameters
        if let languageCode {
            parameters = STTGenerateParameters(language: model.languageHint(for: languageCode))
        }
        let output = loaded.generate(audio: MLXArray(samples), generationParameters: parameters)
        return output.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadTranscriber(_ model: VoiceModel, directory: URL) async throws -> any STTGenerationModel {
        if let transcriber, transcriber.id == model.id { return transcriber.model }
        guard MLXDeviceGate.hasMetalDevice else { throw NeuralVoiceError.unsupportedDevice }
        transcriber = nil
        let cache = HubCache(cacheDirectory: directory)
        let loaded: any STTGenerationModel = switch model.transcriber {
        case .whisper: try await WhisperModel.fromPretrained(model.repository, cache: cache)
        case .parakeet: try await ParakeetModel.fromPretrained(model.repository, cache: cache)
        case .qwen: try await Qwen3ASRModel.fromPretrained(model.repository, cache: cache)
        }
        transcriber = (model.id, loaded)
        return loaded
    }

    func unload() {
        // Touching the MLX cache starts Metal, which is pointless (and fails in the simulator)
        // when no speech model was ever loaded.
        guard voice != nil || transcriber != nil else { return }
        voice = nil
        transcriber = nil
        Memory.clearCache()
    }
}
