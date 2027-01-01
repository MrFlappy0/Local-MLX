import NaturalLanguage
import Observation
@preconcurrency import Translation

/// The text being translated. It outlives the screen, so leaving it loses nothing.
@MainActor
@Observable
final class TextTranslation {
    var source = "" {
        didSet { if source != oldValue { clearResult() } }
    }
    /// Empty detects the language from the text.
    var sourceLanguage = "" {
        didSet { if sourceLanguage != oldValue { clearResult() } }
    }
    private(set) var result = ""
    var errorMessage: String?
    var isTranslating = false

    func clearResult() {
        result = ""
        errorMessage = nil
    }

    /// The language to translate from, detected when the user left it open.
    var resolvedSource: Locale.Language? {
        if !sourceLanguage.isEmpty { return Locale.Language(identifier: sourceLanguage) }
        return NLLanguageRecognizer.dominantLanguage(for: source).map { Locale.Language(identifier: $0.rawValue) }
    }

    /// Same language and same writing: Simplified to Traditional Chinese is still a translation.
    nonisolated static func isSameLanguage(_ first: Locale.Language, _ second: Locale.Language) -> Bool {
        let first = Locale.Language(identifier: first.maximalIdentifier)
        let second = Locale.Language(identifier: second.maximalIdentifier)
        return first.languageCode == second.languageCode && first.script == second.script
    }

    /// Runs inside `translationTask`, which asks before downloading a missing language.
    func run(with session: TranslationSession) async {
        let text = source
        let layout = TranslationSegments.split(text)
        do {
            // One at a time: a batch request cannot cross to the translator.
            var translated: [String] = []
            for piece in layout.joined() {
                try Task.checkCancellation()
                translated.append(try await session.translate(piece).targetText)
            }
            if text == source { result = TranslationSegments.join(translated, like: layout) }
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
        isTranslating = false
    }
}

/// Cuts a text into pieces a translator can take and puts the translations back in the same paragraphs.
nonisolated enum TranslationSegments {
    static func split(_ text: String, maximumLength: Int = 1_500) -> [[String]] {
        text.components(separatedBy: "\n").map { line in
            TextSummarizer.pieces(of: line, maximumLength: maximumLength)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
    }

    static func join(_ translated: [String], like layout: [[String]]) -> String {
        var rest = translated[...]
        return layout.map { paragraph in
            let pieces = rest.prefix(paragraph.count)
            rest = rest.dropFirst(paragraph.count)
            return pieces.joined(separator: " ")
        }
        .joined(separator: "\n")
    }
}
