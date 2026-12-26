@preconcurrency import AVFoundation
import Speech
#if os(iOS)
import UIKit
#endif

nonisolated enum AudioTranscriptionError: LocalizedError, Equatable, Sendable {
    case unreadable
    case noSpeech
    case appleTranscriberUnavailable
    case unsupportedLanguage
    case interrupted

    var errorDescription: String? {
        switch self {
        case .unreadable:
            localizedString("This audio file could not be read.")
        case .noSpeech:
            localizedString("No speech was found in this file.")
        case .appleTranscriberUnavailable:
            localizedString("Apple's transcriber isn't available on this device. Install a transcription model in Voice settings.")
        case .unsupportedLanguage:
            localizedString("Apple's transcriber doesn't support this language. Install a transcription model in Voice settings.")
        case .interrupted:
            localizedString("Transcription stopped because Local MLX left the foreground.")
        }
    }
}

/// Turns a recording into text on this device: with the dictation model the user installed when it
/// knows the language, otherwise with Apple's transcribers.
@MainActor
enum AudioFileTranscriber {
    static func installedModel(for locale: Locale) -> VoiceModel? {
        VoiceModelStore.shared.dictationModel(for: locale)
    }

    /// Apple keeps one speech model per language and downloads it on first use.
    static func needsAppleDownload(for locale: Locale) async -> Bool {
        guard installedModel(for: locale) == nil, let engine = await AppleEngine(locale: locale) else { return false }
        return await AssetInventory.status(forModules: [engine.module]) != .installed
    }

    /// `onProgress` receives the share of the file done and the text so far.
    static func transcribe(
        _ url: URL,
        locale: Locale,
        onProgress: @MainActor (Double, String) -> Void
    ) async throws -> String {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        let text = if let model = installedModel(for: locale) {
            try await transcribe(url, with: model, locale: locale, onProgress: onProgress)
        } else {
            try await transcribeWithApple(url, locale: locale, onProgress: onProgress)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AudioTranscriptionError.noSpeech }
        return trimmed
    }

    private static func transcribe(
        _ url: URL,
        with model: VoiceModel,
        locale: Locale,
        onProgress: @MainActor (Double, String) -> Void
    ) async throws -> String {
        let directory = VoiceModelStore.shared.directory(for: model)
        guard let reader = try? AudioChunkReader(url: url) else { throw AudioTranscriptionError.unreadable }
        defer { Task { await NeuralVoiceEngine.shared.unload() } }

        var parts: [String] = []
        while let chunk = try await reader.next() {
            try Task.checkCancellation()
            #if os(iOS)
            // iOS does not allow GPU work from a background app.
            guard UIApplication.shared.applicationState != .background else {
                throw AudioTranscriptionError.interrupted
            }
            #endif
            // Whisper invents words for silence.
            if AudioChunking.level(of: chunk.samples) > 0.001 {
                let part = try await NeuralVoiceEngine.shared.transcribe(
                    chunk.samples,
                    with: model,
                    directory: directory,
                    languageCode: locale.language.languageCode?.identifier
                )
                if !part.isEmpty { parts.append(part) }
            }
            onProgress(chunk.fraction, parts.joined(separator: " "))
        }
        return parts.joined(separator: " ")
    }

    private static func transcribeWithApple(
        _ url: URL,
        locale: Locale,
        onProgress: @MainActor (Double, String) -> Void
    ) async throws -> String {
        guard let engine = await AppleEngine(locale: locale) else {
            throw SpeechTranscriber.isAvailable
                ? AudioTranscriptionError.unsupportedLanguage
                : AudioTranscriptionError.appleTranscriberUnavailable
        }
        guard let file = try? AVAudioFile(forReading: url) else { throw AudioTranscriptionError.unreadable }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [engine.module]) {
            try await request.downloadAndInstall()
        }
        return switch engine {
        case .conversation(let transcriber):
            try await collect(from: transcriber, file: file, onProgress: onProgress) { String($0.text.characters) }
        case .dictation(let transcriber):
            try await collect(from: transcriber, file: file, onProgress: onProgress) { String($0.text.characters) }
        }
    }

    private static func collect<Module: SpeechModule>(
        from module: Module,
        file: AVAudioFile,
        onProgress: @MainActor (Double, String) -> Void,
        words: (Module.Result) -> String
    ) async throws -> String {
        let duration = max(Double(file.length) / file.processingFormat.sampleRate, 0.1)
        let analyzer = SpeechAnalyzer(modules: [module])
        var text = ""
        var spokenUntil = 0.0
        do {
            try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
            for try await result in module.results {
                text = Self.appending(words(result), to: text, pause: result.range.start.seconds - spokenUntil)
                spokenUntil = result.range.end.seconds
                onProgress(min(max(spokenUntil / duration, 0), 1), text)
            }
            try Task.checkCancellation()
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return text
    }

    /// A long pause starts a new paragraph.
    nonisolated static func appending(_ part: String, to text: String, pause: Double) -> String {
        let words = part.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return text }
        guard !text.isEmpty else { return words }
        if pause >= 1.5 { return text + "\n\n" + words }
        return text + (text.last?.isWhitespace == true || part.first?.isWhitespace == true ? "" : " ") + part
    }
}

/// Apple's transcriber for a language: the conversational one, else the dictation one, which covers
/// more languages.
private enum AppleEngine {
    case conversation(SpeechTranscriber)
    case dictation(DictationTranscriber)

    init?(locale: Locale) async {
        if SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            self = .conversation(SpeechTranscriber(locale: supported, preset: .transcription))
        } else if let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
            self = .dictation(DictationTranscriber(locale: supported, preset: .longDictation))
        } else {
            return nil
        }
    }

    var module: any SpeechModule {
        switch self {
        case .conversation(let transcriber): transcriber
        case .dictation(let transcriber): transcriber
        }
    }
}
