import Foundation

/// A speech model the user can install: either a voice that reads replies or a dictation transcriber.
nonisolated struct VoiceModel: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case voice, dictation }

    let id: String
    let kind: Kind
    let name: String
    let repository: String
    let approximateBytes: Int64
    /// Primary language codes. Empty means multilingual.
    let languages: [String]
    var speaker: String?
    let license: String

    func supports(languageCode: String) -> Bool {
        languages.isEmpty || languages.contains(languageCode)
    }
}

nonisolated enum VoiceModelCatalog {
    /// Identifier of the built-in Apple voice and Apple dictation, which need no download.
    static let systemID = "system"

    static let all: [VoiceModel] = [
        VoiceModel(id: "soprano", kind: .voice, name: "Soprano 80M",
                   repository: "mlx-community/Soprano-80M-bf16",
                   approximateBytes: 221_000_000, languages: ["en"], license: "Apache 2.0"),
        VoiceModel(id: "pocket", kind: .voice, name: "Pocket TTS",
                   repository: "mlx-community/pocket-tts",
                   approximateBytes: 240_000_000, languages: ["en"], speaker: "alba", license: "CC BY 4.0"),
        VoiceModel(id: "marvis", kind: .voice, name: "Marvis 250M",
                   repository: "Marvis-AI/marvis-tts-250m-v0.2-MLX-8bit",
                   approximateBytes: 672_000_000, languages: ["en", "fr", "de"], license: "Apache 2.0"),
        VoiceModel(id: "qwen3", kind: .voice, name: "Qwen3-TTS 0.6B",
                   repository: "mlx-community/Qwen3-TTS-12Hz-0.6B-CustomVoice-8bit",
                   approximateBytes: 1_974_000_000,
                   languages: ["en", "zh", "ja", "ko", "de", "fr", "ru", "pt", "es", "it"],
                   speaker: "Vivian", license: "Apache 2.0"),
        VoiceModel(id: "whisper-tiny", kind: .dictation, name: "Whisper Tiny",
                   repository: "openai/whisper-tiny",
                   approximateBytes: 155_000_000, languages: [], license: "Apache 2.0"),
        VoiceModel(id: "whisper-base", kind: .dictation, name: "Whisper Base",
                   repository: "openai/whisper-base",
                   approximateBytes: 295_000_000, languages: [], license: "Apache 2.0"),
        VoiceModel(id: "whisper-turbo", kind: .dictation, name: "Whisper Large v3 Turbo",
                   repository: "mlx-community/whisper-large-v3-turbo",
                   approximateBytes: 1_614_000_000, languages: [], license: "MIT"),
    ]

    static func models(of kind: VoiceModel.Kind) -> [VoiceModel] {
        all.filter { $0.kind == kind }
    }

    static func model(id: String) -> VoiceModel? {
        all.first { $0.id == id }
    }
}

nonisolated enum VoicePreferenceKeys {
    static let voiceModel = "localMLX.speechVoiceModel"
    static let dictationModel = "localMLX.dictationModel"
}
