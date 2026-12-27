import Foundation

/// A speech model the user can install: either a voice that reads replies or a dictation transcriber.
nonisolated struct VoiceModel: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case voice, dictation }

    /// The architecture that turns speech into text, which decides how the model is loaded.
    enum Transcriber: Sendable { case whisper, parakeet, qwen }

    let id: String
    let kind: Kind
    let name: String
    let repository: String
    let approximateBytes: Int64
    /// Primary language codes. Empty means multilingual.
    let languages: [String]
    var speaker: String?
    /// For a voice that speaks each language with its own speaker, by language code.
    var speakers: [String: String] = [:]
    var transcriber = Transcriber.whisper
    let license: String

    func supports(languageCode: String) -> Bool {
        languages.isEmpty || languages.contains(languageCode)
    }

    func speaker(for languageCode: String) -> String? {
        speakers[languageCode] ?? speaker
    }

    /// The language hint the model understands: Qwen wants a name, the others a code.
    func languageHint(for code: String) -> String {
        transcriber == .qwen
            ? Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
            : code
    }
}

nonisolated enum VoiceModelCatalog {
    /// Identifier of the built-in Apple voice and Apple dictation, which need no download.
    static let systemID = "system"

    /// Said once in each language when a multilingual voice is installed.
    static let greetings = [
        "en": "Hello.", "fr": "Bonjour.", "es": "Hola.", "it": "Ciao.", "pt": "Olá.", "hi": "नमस्ते।",
    ]

    static let all: [VoiceModel] = [
        VoiceModel(id: "kokoro", kind: .voice, name: "Kokoro 82M",
                   repository: "mlx-community/Kokoro-82M-bf16",
                   approximateBytes: 360_000_000, languages: ["en", "fr", "es", "it", "pt", "hi"],
                   speaker: "af_heart",
                   speakers: ["en": "af_heart", "fr": "ff_siwis", "es": "ef_dora",
                              "it": "if_sara", "pt": "pf_dora", "hi": "hf_alpha"],
                   license: "Apache 2.0"),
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
        VoiceModel(id: "whisper-small", kind: .dictation, name: "Whisper Small",
                   repository: "openai/whisper-small",
                   approximateBytes: 970_000_000, languages: [], license: "Apache 2.0"),
        VoiceModel(id: "qwen3-asr", kind: .dictation, name: "Qwen3-ASR 0.6B",
                   repository: "mlx-community/Qwen3-ASR-0.6B-8bit",
                   approximateBytes: 1_011_000_000,
                   languages: ["zh", "en", "ar", "de", "fr", "es", "pt", "id", "it", "ko", "ru", "th", "vi", "ja",
                               "tr", "hi", "ms", "nl", "sv", "da", "fi", "pl", "cs", "fa", "el", "hu", "ro"],
                   transcriber: .qwen, license: "Apache 2.0"),
        VoiceModel(id: "whisper-turbo", kind: .dictation, name: "Whisper Large v3 Turbo",
                   repository: "mlx-community/whisper-large-v3-turbo",
                   approximateBytes: 1_614_000_000, languages: [], license: "MIT"),
        VoiceModel(id: "parakeet-v3", kind: .dictation, name: "Parakeet TDT 0.6B v3",
                   repository: "mlx-community/parakeet-tdt-0.6b-v3",
                   approximateBytes: 2_509_000_000,
                   languages: ["en", "fr", "de", "es", "it", "pt", "nl", "pl", "ru", "uk", "cs", "sk", "hu",
                               "ro", "bg", "hr", "sl", "el", "da", "sv", "fi", "et", "lv", "lt", "mt"],
                   transcriber: .parakeet, license: "CC BY 4.0"),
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
