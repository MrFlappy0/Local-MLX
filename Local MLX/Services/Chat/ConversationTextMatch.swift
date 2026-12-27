import Foundation

/// Finding words in messages. Case, accents and character width do not matter.
nonisolated enum ConversationTextMatch {
    private static let options: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive, .widthInsensitive,
    ]
    private static let charactersBefore = 24
    private static let charactersAfter = 60

    static func range(of needle: String, in text: String) -> Range<String.Index>? {
        text.range(of: needle, options: options, locale: .current)
    }

    /// The messages that contain the text as typed, in conversation order.
    static func matchingMessageIDs(in messages: [ChatMessage], query: String) -> [UUID] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return messages.filter { range(of: needle, in: $0.content) != nil }.map(\.id)
    }

    /// The same search away from the main actor, for long chats.
    @concurrent static func matchingMessageIDsInBackground(
        in messages: [ChatMessage],
        query: String
    ) async -> [UUID] {
        matchingMessageIDs(in: messages, query: query)
    }

    /// A line around the first match in the messages. The whole query is preferred, then its longest words.
    static func snippet(in messages: [ChatMessage], query: String) -> String? {
        let phrase = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = phrase.split(whereSeparator: \.isWhitespace).map(String.init)
        let needles = [phrase] + words.sorted { $0.count > $1.count }

        for needle in needles where !needle.isEmpty {
            for message in messages {
                if let match = range(of: needle, in: message.content) {
                    return excerpt(of: message.content, around: match)
                }
            }
        }
        return nil
    }

    private static func excerpt(of text: String, around match: Range<String.Index>) -> String {
        let start = text.index(match.lowerBound, offsetBy: -charactersBefore, limitedBy: text.startIndex)
            ?? text.startIndex
        let end = text.index(match.upperBound, offsetBy: charactersAfter, limitedBy: text.endIndex)
            ?? text.endIndex
        let line = text[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (start > text.startIndex ? "…" : "") + line + (end < text.endIndex ? "…" : "")
    }
}
