import Foundation

/// What can be asked about text picked in another app, from the Services menu or the share sheet.
nonisolated enum QuickTextAction: String, CaseIterable, Identifiable, Sendable {
    case summarize
    case rewrite
    case translate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .summarize: String(localized: "Summarize")
        case .rewrite: String(localized: "Rewrite")
        case .translate: String(localized: "Translate")
        }
    }

    var symbol: String {
        switch self {
        case .summarize: "text.alignleft"
        case .rewrite: "pencil.line"
        case .translate: "character.bubble"
        }
    }

    func prompt(for text: String, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        let instruction: String
        switch self {
        case .summarize:
            instruction = String(localized: "Summarize the text below in a few sentences. Keep the facts and do not add any.")
        case .rewrite:
            instruction = String(localized: "Rewrite the text below so it is clearer and more fluent, in the same language. Return only the new text.")
        case .translate:
            let (target, fallback) = Self.languages(preferredLanguages)
            instruction = String(localized: "Translate the text below into \(target). If it is already in \(target), translate it into \(fallback). Return only the translation.")
        }
        return instruction + "\n\n" + text
    }

    /// The person's first language, and another one for text already written in it.
    static func languages(_ preferred: [String]) -> (target: String, fallback: String) {
        var codes: [String] = []
        for identifier in preferred {
            guard let code = Locale(identifier: identifier).language.languageCode?.identifier,
                  !codes.contains(code)
            else { continue }
            codes.append(code)
        }
        let first = codes.first ?? "en"
        let second = codes.dropFirst().first ?? (first == "en" ? "fr" : "en")
        func name(_ code: String) -> String {
            Locale.current.localizedString(forLanguageCode: code) ?? code
        }
        return (name(first), name(second))
    }
}
