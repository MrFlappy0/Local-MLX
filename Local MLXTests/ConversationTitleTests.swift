import Foundation
import Testing
@testable import Local_MLX

@Suite("Automatic conversation titles")
@MainActor
struct ConversationTitleTests {
    private let store = LocalConversationStore(
        rootURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLX-Titles-\(UUID().uuidString)", isDirectory: true)
    )

    private func savedConversation() async throws -> LocalConversation {
        try await store.save(LocalConversation(messages: [
            ChatMessage(id: UUID(), role: .user, content: "How do I bake sourdough bread at home?"),
            ChatMessage(id: UUID(), role: .assistant, content: "Start with an active starter.")
        ]))
    }

    @Test(arguments: [
        ("Bonjour ! comment faire du pain ? Merci.", "Comment faire du pain"),
        ("## **Fix** my build. It fails.", "Fix my build"),
        ("```swift\nlet a = 1\n```\nexplain this code", "Explain this code")
    ])
    func heuristicCleansFirstSentence(prompt: String, expected: String) {
        #expect(ConversationTitleGenerator.heuristicTitle(from: prompt) == expected)
    }

    @Test func heuristicShortensAtWordBoundary() throws {
        let prompt = String(repeating: "word ", count: 40)
        let title = try #require(ConversationTitleGenerator.heuristicTitle(from: prompt))
        #expect(title.count <= 49)
        #expect(title.hasSuffix("word…"))
    }

    @Test func modelReplyIsCleanedOrRejected() {
        #expect(ConversationTitleGenerator.sanitizedModelTitle("Title: \"Sourdough basics.\"") == "Sourdough basics")
        #expect(ConversationTitleGenerator.sanitizedModelTitle(String(repeating: "no ", count: 20)) == nil)
    }

    @Test func titleIsSavedAndSynced() async throws {
        let conversation = try await savedConversation()
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        let synced = SyncRecorder()
        viewModel.onConversationSaved = { await synced.record($0.title) }

        await viewModel.applyAutomaticTitle(to: conversation.id) { _, _ in "Sourdough basics" }

        #expect(try await store.readConversation(id: conversation.id)?.title == "Sourdough basics")
        #expect(await synced.titles == ["Sourdough basics"])
    }

    @Test func renameDuringGenerationWins() async throws {
        let conversation = try await savedConversation()
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)

        await viewModel.applyAutomaticTitle(to: conversation.id) { [store] _, _ in
            _ = try? await store.rename(id: conversation.id, to: "My bread")
            return "Sourdough basics"
        }

        #expect(try await store.readConversation(id: conversation.id)?.title == "My bread")
    }

    @Test func deletedConversationStaysDeleted() async throws {
        let conversation = try await savedConversation()
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        let synced = SyncRecorder()
        viewModel.onConversationSaved = { await synced.record($0.title) }

        await viewModel.applyAutomaticTitle(to: conversation.id) { [store] _, _ in
            _ = try? await store.delete(id: conversation.id)
            return "Sourdough basics"
        }

        #expect(try await store.readConversation(id: conversation.id) == nil)
        #expect(await synced.titles.isEmpty)
    }

    @Test func staleSaveKeepsGeneratedTitle() async throws {
        let conversation = try await savedConversation()
        _ = try await store.applyGeneratedTitle("Sourdough basics", id: conversation.id)

        let saved = try await store.save(conversation)

        #expect(saved.title == "Sourdough basics")
    }
}

private actor SyncRecorder {
    private(set) var titles: [String] = []

    func record(_ title: String) {
        titles.append(title)
    }
}
