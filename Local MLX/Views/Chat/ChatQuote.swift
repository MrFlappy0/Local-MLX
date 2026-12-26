import Foundation

/// A passage of an earlier message, quoted at the top of the next one.
nonisolated enum ChatQuote {
    static let maximumCharacters = 400

    static func block(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let passage = trimmed.count > maximumCharacters
            ? String(trimmed.prefix(maximumCharacters)) + "…"
            : trimmed
        return passage
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { "> \($0)" }
            .joined(separator: "\n") + "\n\n"
    }
}
