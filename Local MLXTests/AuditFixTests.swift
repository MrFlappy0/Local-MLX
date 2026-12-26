import Foundation
import Testing
@testable import Local_MLX

@Suite("Chat versions are never lost")
@MainActor
struct ChatVersionSafetyTests {
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "ChatVersions-\(UUID().uuidString)")
    }

    private func makeViewModel(
        _ engine: FakeChatEngine,
        root: URL,
        store: LocalConversationStore
    ) async -> LocalChatViewModel {
        let viewModel = LocalChatViewModel(
            engine: engine,
            conversationStore: store,
            dependencies: AppDependencies.isolated(in: root)
        )
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: root)
        return viewModel
    }

    @Test("a regeneration that yields nothing leaves the later turns on disk")
    func emptyRegenerationKeepsTheStoredChat() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalConversationStore(rootURL: root.appending(path: "chats"))
        let viewModel = await makeViewModel(
            FakeChatEngine(replies: ["First", "Second", ""]),
            root: root,
            store: store
        )
        await viewModel.send("one")
        await viewModel.send("two")

        await viewModel.regenerateResponse(forAssistantMessageID: viewModel.messages[1].id)

        #expect(viewModel.messages.map(\.content) == ["one", "First", "two", "Second"])
        let stored = try #require(try await store.load().conversations.first)
        #expect(stored.messages.map(\.content) == ["one", "First", "two", "Second"])
    }

    @Test("a version written by something else is kept as a copy before saving over it")
    func externalVersionIsKept() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalConversationStore(rootURL: root.appending(path: "chats"))
        let viewModel = await makeViewModel(FakeChatEngine(), root: root, store: store)
        await viewModel.send("one")

        var external = try #require(try await store.load().conversations.first)
        external.messages.append(ChatMessage(id: UUID(), role: .user, content: "from another device"))
        _ = try await store.save(external)
        await viewModel.send("two")

        let stored = try await store.load().conversations
        #expect(stored.count == 2)
        let copy = try #require(stored.first { $0.syncConflictOriginalID == external.id })
        #expect(copy.messages.last?.content == "from another device")
    }

    @Test("a restored chat takes the restore date when one is given")
    func restoredChatIsDatedAgain() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = LocalConversationStore(rootURL: root.appending(path: "source"))
        _ = try await source.save(
            LocalConversation(
                updatedAt: Date(timeIntervalSince1970: 1_000),
                messages: [ChatMessage(id: UUID(), role: .user, content: "old chat")]
            ),
            preserveTimestamp: true
        )
        let backup = try await source.exportBackup()
        let target = root.appending(path: "target")
        let store = LocalConversationStore(rootURL: target)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let restoreDate = Date(timeIntervalSince1970: 2_000_000)

        _ = try await store.importBackup(data: backup.data, into: target, datingRestoredChats: restoreDate)

        #expect(try await store.load().conversations.first?.updatedAt == restoreDate)
    }
}

@Suite("Memory keeps facts about different people apart")
struct MemoryReplacementTests {
    @Test("shared words are not enough to replace a fact")
    func similarSentenceIsAdded() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "MemoryApart-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalMemoryStore(fileURL: root.appending(path: "memory.json"))

        _ = try await store.remember("My dog is named Rex")
        _ = try await store.remember("My friend's dog is named Rex too")

        #expect(try await store.entries().count == 2)
    }
}
