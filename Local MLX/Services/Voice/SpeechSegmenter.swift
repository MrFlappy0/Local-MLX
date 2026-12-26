import Foundation
import NaturalLanguage

/// A run of text in one language, read with one voice.
nonisolated struct SpeechSegment: Equatable, Sendable {
    var text: String
    let languageCode: String
}

/// Cuts a reply into runs of the same language, so a reply mixing languages is read
/// with the right voice and accent for each.
nonisolated enum SpeechSegmenter {
    /// Fewer letters than this are too little to guess a language from.
    static let minimumCharactersToDetect = 16

    static func segments(markdown: String, fallbackLanguageCode: String) -> [SpeechSegment] {
        let withoutCode = markdown.replacingOccurrences(of: #"```[\s\S]*?```"#, with: "\n", options: .regularExpression)
        // Lines are kept apart: headings and list items often have no punctuation.
        let sentences = withoutCode.split(whereSeparator: \.isNewline).flatMap { line in
            NeuralSpeechPlayer.sentences(in: ResponseSpeechCoordinator.plainSpeechText(from: String(line)))
        }
        guard !sentences.isEmpty else { return [] }

        // The language of the whole reply decides for the sentences too short to tell.
        let overall = languageCode(of: sentences.joined(separator: " ")) ?? fallbackLanguageCode
        var segments: [SpeechSegment] = []
        for sentence in sentences {
            let code = languageCode(of: sentence) ?? segments.last?.languageCode ?? overall
            if segments.last?.languageCode == code {
                segments[segments.count - 1].text += " " + sentence
            } else {
                segments.append(SpeechSegment(text: sentence, languageCode: code))
            }
        }
        return segments
    }

    /// Detects only among the languages the app offers, which avoids near neighbours such as
    /// Catalan for French.
    static func languageCode(of text: String) -> String? {
        guard text.count >= minimumCharactersToDetect else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [
            .english, .french, .german, .spanish, .italian, .portuguese,
            .simplifiedChinese, .japanese, .korean, .russian, .arabic, .hindi,
        ]
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage,
              recognizer.languageHypotheses(withMaximum: 1)[language, default: 0] >= 0.6
        else { return nil }
        return String(language.rawValue.prefix(2))
    }
}
