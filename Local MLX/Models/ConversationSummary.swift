import Foundation

/// What history lists show about a chat. The transcript is read from disk when the chat opens.
nonisolated struct ConversationSummary: Equatable, Identifiable, Sendable {
    private static let previewLength = 300

    let id: UUID
    let createdAt: Date
    let updatedAt: Date
    let title: String
    let modelID: UUID?
    let modelName: String?
    let projectName: String?
    let pinned: Bool
    let archived: Bool
    let syncConflictOriginalID: UUID?
    let preview: String

    init(_ conversation: LocalConversation) {
        id = conversation.id
        createdAt = conversation.createdAt
        updatedAt = conversation.updatedAt
        title = conversation.title
        modelID = conversation.modelID
        modelName = conversation.modelName
        projectName = conversation.normalizedProjectName
        pinned = conversation.pinned
        archived = conversation.archived
        syncConflictOriginalID = conversation.syncConflictOriginalID
        preview = String(conversation.preview.prefix(Self.previewLength))
    }

    var normalizedProjectName: String? { projectName }

    /// The most recently changed chat first.
    static func isMoreRecent(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        return lhs.createdAt > rhs.createdAt
    }
}

/// The text of a chat folded once, so that searching does not compare the transcript again each time.
nonisolated struct ConversationSearchText: Sendable {
    private let bytes: Data

    init(_ conversation: LocalConversation) {
        let text = ([conversation.title, conversation.modelName ?? ""] + conversation.messages.map(\.content))
            .joined(separator: "\n")
        bytes = Self.folded(text)
    }

    /// Case, accents and character width do not matter.
    static func folded(_ text: String) -> Data {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
        return Data(folded.precomposedStringWithCanonicalMapping.utf8)
    }

    /// True when every folded word appears somewhere in the chat, in any order.
    func contains(all words: [Data]) -> Bool {
        words.allSatisfy { word in
            bytes.withUnsafeBytes { haystack in
                word.withUnsafeBytes { needle in
                    needle.isEmpty || memmem(haystack.baseAddress, haystack.count, needle.baseAddress, needle.count) != nil
                }
            }
        }
    }
}
