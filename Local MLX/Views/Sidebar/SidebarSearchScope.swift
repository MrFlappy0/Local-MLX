import SwiftUI

/// What the chat files said about a sidebar search.
nonisolated struct SidebarSearchHits: Equatable, Sendable {
    var query = ""
    var matches: Set<UUID> = []
    /// The text around the match, for chats where it is inside a message.
    var snippets: [UUID: String] = [:]
}

extension LocalConversationStore {
    func searchSnippet(id: UUID, query: String) throws -> String? {
        guard let conversation = try readConversation(id: id) else { return nil }
        return ConversationTextMatch.snippet(in: conversation.messages, query: query)
    }
}

/// Searches the transcripts while the sidebar search is typed, and hands the results to its content.
struct SidebarSearchScope<Content: View>: View {
    /// Enough rows to fill the sidebar; reading every matching chat for its snippet would be wasted.
    private static var snippetLimit: Int { 40 }

    let query: String
    let store: LocalConversationStore
    /// The second argument is true while the transcripts are still being read.
    @ViewBuilder let content: (SidebarSearchHits, Bool) -> Content

    @State private var hits = SidebarSearchHits()

    var body: some View {
        // The results of an earlier query are never shown.
        let isCurrent = hits.query == query
        content(isCurrent ? hits : SidebarSearchHits(), !query.isEmpty && !isCurrent)
            .task(id: query) { await search(query) }
    }

    private func search(_ query: String) async {
        guard !query.isEmpty else {
            hits = SidebarSearchHits()
            return
        }
        do {
            // Waits for a pause in typing; the next keystroke cancels this task.
            try await Task.sleep(for: .milliseconds(250))
            let found = try await store.search(query).conversations
            try Task.checkCancellation()
            var result = SidebarSearchHits(query: query, matches: Set(found.map(\.id)))
            hits = result

            for conversation in found.prefix(Self.snippetLimit) {
                let snippet = try await store.searchSnippet(id: conversation.id, query: query)
                try Task.checkCancellation()
                result.snippets[conversation.id] = snippet
            }
            hits = result
        } catch is CancellationError {
            return
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Sidebar search")
            // Title matches stay listed.
            if hits.query != query { hits = SidebarSearchHits(query: query) }
        }
    }
}
