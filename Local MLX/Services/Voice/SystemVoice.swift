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

    /// `preferred` gives the regional accent when it speaks the same language as the text.
    static func voice(languageCode: String, preferred: Locale) -> AVSpeechSynthesisVoice? {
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
