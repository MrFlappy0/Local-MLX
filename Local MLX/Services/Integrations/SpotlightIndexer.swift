import CoreSpotlight
import Foundation

/// Lists chats in Spotlight when the user asks for it. Titles only: messages are never indexed.
nonisolated enum SpotlightIndexer {
    static let enabledKey = "localMLX.spotlightEnabled"
    private static let domain = "com.theonoel.LocalMLX.conversations"

    static func items(for conversations: [ConversationSummary]) -> [CSSearchableItem] {
        conversations.map { conversation in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = conversation.title
            attributes.contentModificationDate = conversation.updatedAt
            return CSSearchableItem(
                uniqueIdentifier: conversation.id.uuidString,
                domainIdentifier: domain,
                attributeSet: attributes
            )
        }
    }

    /// Replaces the whole list, so renames and deletions follow. Turned off, it removes everything.
    static func update(_ conversations: [ConversationSummary], enabled: Bool) async {
        let index = CSSearchableIndex.default()
        do {
            try await index.deleteSearchableItems(withDomainIdentifiers: [domain])
            if enabled, !conversations.isEmpty {
                try await index.indexSearchableItems(items(for: conversations))
            }
        } catch {
            // Spotlight is a convenience; the next change tries again.
        }
    }
}
