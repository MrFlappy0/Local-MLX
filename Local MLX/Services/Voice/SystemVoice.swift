import AVFoundation

/// Picks the Apple voice that reads a text: the best one installed for its language.
nonisolated enum SystemVoice {
    struct Candidate: Equatable {
        let identifier: String
        let language: String
        /// 1 default, 2 enhanced, 3 premium.
        let quality: Int
        var isNovelty = false
    }

    /// The identifier of the best downloaded voice, or nil when only the standard ones are there.
    static func bestIdentifier(languageCode: String, preferred: String, among voices: [Candidate]) -> String? {
        voices
            .filter { $0.quality > 1 && !$0.isNovelty && $0.language.hasPrefix(languageCode + "-") }
            .max { ($0.quality, $0.language == preferred ? 1 : 0) < ($1.quality, $1.language == preferred ? 1 : 0) }?
            .identifier
    }

    /// Voices the user picked in Settings, by language code.
    static let choicesKey = "localMLX.voiceByLanguage"

    static func choices(in defaults: UserDefaults = .standard) -> [String: String] {
        defaults.dictionary(forKey: choicesKey) as? [String: String] ?? [:]
    }

    /// An empty identifier goes back to the best installed voice.
    static func choose(_ identifier: String, languageCode: String, in defaults: UserDefaults = .standard) {
        var choices = choices(in: defaults)
        choices[languageCode] = identifier.isEmpty ? nil : identifier
        defaults.set(choices, forKey: choicesKey)
    }

    /// The installed voices of one language, best first, without the novelty ones.
    static func installedVoices(languageCode: String) -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(languageCode + "-") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { ($0.quality.rawValue, $1.name) > ($1.quality.rawValue, $0.name) }
    }

    /// `preferred` gives the regional accent when it speaks the same language as the text.
    static func voice(languageCode: String, preferred: Locale) -> AVSpeechSynthesisVoice? {
        // A removed voice falls back to the automatic choice.
        if let chosen = choices()[languageCode], let voice = AVSpeechSynthesisVoice(identifier: chosen) {
            return voice
        }
        let sameLanguage = preferred.language.languageCode?.identifier == languageCode
        let identifier = sameLanguage ? preferred.identifier(.bcp47) : languageCode
        let candidates = AVSpeechSynthesisVoice.speechVoices().map {
            Candidate(identifier: $0.identifier, language: $0.language, quality: $0.quality.rawValue,
                      isNovelty: $0.voiceTraits.contains(.isNoveltyVoice))
        }
        if let best = bestIdentifier(languageCode: languageCode, preferred: identifier, among: candidates) {
            return AVSpeechSynthesisVoice(identifier: best)
        }
        return AVSpeechSynthesisVoice(language: identifier) ?? AVSpeechSynthesisVoice(language: languageCode)
    }
}
