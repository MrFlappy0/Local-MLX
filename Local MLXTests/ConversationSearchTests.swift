import Foundation
import Testing

@testable import Local_MLX

@Suite("Conversation search")
struct ConversationSearchTests {
    private func message(_ content: String) -> ChatMessage {
        ChatMessage(id: UUID(), role: .user, content: content)
    }

    @Test("finding ignores case and accents")
    func findsMessages() {
        let messages = [message("Une Écologie locale"), message("Nothing here"), message("ECOLOGIE")]

        let ids = ConversationTextMatch.matchingMessageIDs(in: messages, query: " ecologie ")

        #expect(ids == [messages[0].id, messages[2].id])
        #expect(ConversationTextMatch.matchingMessageIDs(in: messages, query: "  ").isEmpty)
    }

    @Test("a snippet shows the words around the match on one line")
    func makesSnippet() throws {
        let long = String(repeating: "before ", count: 20) + "the\nÉcole " + String(repeating: "after ", count: 30)

        let snippet = try #require(ConversationTextMatch.snippet(in: [message(long)], query: "ecole"))

        #expect(snippet.hasPrefix("…"))
        #expect(snippet.hasSuffix("…"))
        #expect(snippet.contains("the École after"))
        #expect(!snippet.contains("\n"))
    }

    @Test("a snippet falls back to one word, and is absent without a match")
    func snippetFallback() {
        let messages = [message("Apples are red"), message("Bananas are yellow")]

        #expect(ConversationTextMatch.snippet(in: messages, query: "yellow apples") == "Bananas are yellow")
        #expect(ConversationTextMatch.snippet(in: messages, query: "cherry") == nil)
    }

    @Test("title matches stay first when full-text matches arrive")
    func ordersResults() {
        let inMessages = ConversationSummary(LocalConversation(title: "Other"))
        let inTitle = ConversationSummary(LocalConversation(title: "Garden"))
        let unrelated = ConversationSummary(LocalConversation(title: "Unrelated"))

        let results = SidebarChatLists.results(
            [inMessages, inTitle, unrelated],
            query: "garden",
            fullTextMatches: [inMessages.id, inTitle.id]
        )

        #expect(results.map(\.id) == [inTitle.id, inMessages.id])
    }

    @Test("the store returns the text around a match inside a message")
    func storeSnippet() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConversationSearchTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = LocalConversationStore(rootURL: rootURL)
        let saved = try await store.save(
            LocalConversation(title: "Trip", messages: [message("We visit Zürich in May")])
        )

        #expect(try await store.search("zurich").conversations.map(\.id) == [saved.id])
        #expect(try await store.searchSnippet(id: saved.id, query: "zurich") == "We visit Zürich in May")
        #expect(try await store.searchSnippet(id: saved.id, query: "trip") == nil)
    }

    @Test("find starts at the newest match, wraps around and keeps its place on refresh")
    @MainActor func navigatesMatches() {
        let find = ChatFindModel()
        let ids = [UUID(), UUID(), UUID()]
        find.present()

        find.update(matches: ids, for: "a")
        #expect(find.target?.messageID == ids[2])

        find.showNext()
        #expect(find.target?.messageID == ids[0])
        find.showPrevious()
        find.showPrevious()
        #expect(find.target?.messageID == ids[1])

        let shown = find.target
        find.update(matches: ids + [UUID()], for: "a")
        #expect(find.target == shown)

        find.update(matches: [], for: "b")
        #expect(find.target == nil)

        find.close()
        #expect(!find.isPresented)
        #expect(find.searchedQuery.isEmpty)
    }
}
