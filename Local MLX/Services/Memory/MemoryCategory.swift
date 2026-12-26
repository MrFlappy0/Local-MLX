import Foundation

/// What a remembered fact is about. Guessed from its words and editable in Settings.
nonisolated enum MemoryCategory: String, CaseIterable, Identifiable, Sendable {
    case about
    case preference
    case work
    case instruction
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .about: localizedString("About You")
        case .preference: localizedString("Preferences")
        case .work: localizedString("Work & Projects")
        case .instruction: localizedString("How to Reply")
        case .other: localizedString("Other")
        }
    }

    var symbolName: String {
        switch self {
        case .about: "person"
        case .preference: "heart"
        case .work: "hammer"
        case .instruction: "text.bubble"
        case .other: "bookmark"
        }
    }

    static func suggested(for text: String) -> MemoryCategory {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        func contains(_ pattern: String) -> Bool {
            folded.range(of: pattern, options: .regularExpression) != nil
        }
        if contains(#"^(always|never|answer|reply|respond|write|use|don't|do not|toujours|jamais|reponds?|ecris|utilise|ne )"#)
            || contains(#"\b(reply|answer|reponses?|repondre)\b"#) {
            return .instruction
        }
        if contains(#"\b(prefers?|likes?|loves?|enjoys?|hates?|dislikes?|favou?rite|prefere|aime|adore|deteste|favori)"#) {
            return .preference
        }
        if contains(#"\b(works?|working|project|job|developer|engineer|company|app|code|travaille|projet|metier|developpeur|ingenieur|entreprise|application)\b"#) {
            return .work
        }
        if contains(#"\b(my name|i am|i'm|i live|i have|born|je m'appelle|mon nom|je suis|j'habite|j'ai|is named|named|lives?|habite)\b"#) {
            return .about
        }
        return .other
    }
}
