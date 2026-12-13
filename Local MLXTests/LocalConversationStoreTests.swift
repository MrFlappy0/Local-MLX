import Foundation
import Testing
@testable import Local_MLX

@Suite("Local conversation store")
struct LocalConversationStoreTests {
    @Test("persists conversations and restores them in most recent order")
    func persistsAndRestoresConversations() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let older = LocalConversation(
            title: "Older conversation",
            createdAt: Date(timeIntervalSince1970: 10),
            messages: [ChatMessage(id: UUID(), role: .user, content: "First prompt")]
        )
        let newer = LocalConversation(
            title: "Newer conversation",
            createdAt: Date(timeIntervalSince1970: 20),
            messages: [ChatMessage(id: UUID(), role: .user, content: "Second prompt")]
        )

        _ = try await store.save(older)
        _ = try await store.save(newer)
        let snapshot = try await LocalConversationStore(rootURL: temporaryDirectory.url).load()

        #expect(snapshot.conversations.map(\.id) == [newer.id, older.id])
        #expect(snapshot.recoveredCorruptFiles == 0)
        #expect(FileManager.default.fileExists(
            atPath: temporaryDirectory.url.appendingPathComponent("history-index.json").path
        ))
    }

    @Test("searches conversation titles, model names, and message content locally")
    func searchesConversationContent() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let conversation = LocalConversation(
            title: "Research notes",
            modelName: "Qwen local",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Remember the blue orchard")]
        )
        let unrelated = LocalConversation(title: "Travel plan")
        _ = try await store.save(conversation)
        _ = try await store.save(unrelated)

        let titleMatches = try await store.search("RESEARCH")
        let modelMatches = try await store.search("qwen")
        let messageMatches = try await store.search("blue orchard")
        let all = try await store.search("   ")

        #expect(titleMatches.conversations.map(\.id) == [conversation.id])
        #expect(modelMatches.conversations.map(\.id) == [conversation.id])
        #expect(messageMatches.conversations.map(\.id) == [conversation.id])
        #expect(all.conversations.count == 2)
    }

    @Test("renames and deletes a conversation")
    func renamesAndDeletesConversation() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let conversation = LocalConversation(title: "Original name")
        _ = try await store.save(conversation)

        let renamed = try await store.rename(id: conversation.id, to: "  Updated name  ")
        #expect(renamed.title == "Updated name")
        #expect(try await store.load().conversations.first?.title == "Updated name")

        let afterDelete = try await store.delete(id: conversation.id)
        #expect(afterDelete.conversations.isEmpty)
        #expect(!FileManager.default.fileExists(
            atPath: temporaryDirectory.url.appendingPathComponent("\(conversation.id.uuidString).json").path
        ))
    }

    @Test("rejects an empty renamed title without changing the saved title")
    func rejectsEmptyRename() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let conversation = LocalConversation(title: "Keep this title")
        _ = try await store.save(conversation)

        do {
            _ = try await store.rename(id: conversation.id, to: "   ")
            Issue.record("An empty title was accepted.")
        } catch { }

        #expect(try await store.load().conversations.first?.title == "Keep this title")
    }

    @Test("exports a readable Markdown transcript")
    func exportsMarkdown() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let conversation = LocalConversation(
            title: "A Markdown chat",
            modelName: "Qwen 3",
            messages: [
                ChatMessage(id: UUID(), role: .user, content: "Explain local inference."),
                ChatMessage(id: UUID(), role: .assistant, content: "The model runs on this device."),
            ]
        )
        _ = try await store.save(conversation)

        let markdown = try await store.exportMarkdown(id: conversation.id)

        #expect(markdown.hasPrefix("# A Markdown chat"))
        #expect(markdown.contains("- Model: Qwen 3"))
        #expect(markdown.contains("## You\n\nExplain local inference."))
        #expect(markdown.contains("## Qwen 3\n\nThe model runs on this device."))
    }

    @Test("preserves a corrupt index and recovers valid conversation files")
    func recoversFromCorruptIndex() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let conversation = LocalConversation(title: "Recoverable conversation")
        _ = try await store.save(conversation)
        try Data("{ definitely not valid json".utf8).write(
            to: temporaryDirectory.url.appendingPathComponent("history-index.json")
        )

        let snapshot = try await store.load()
        let quarantineURL = temporaryDirectory.url.appendingPathComponent("Quarantine", isDirectory: true)
        let quarantinedFiles = try FileManager.default.contentsOfDirectory(at: quarantineURL, includingPropertiesForKeys: nil)
        let preservedIndex = try Data(contentsOf: try #require(quarantinedFiles.first))

        #expect(snapshot.conversations.map(\.id) == [conversation.id])
        #expect(snapshot.recoveredCorruptFiles == 1)
        #expect(String(decoding: preservedIndex, as: UTF8.self) == "{ definitely not valid json")
    }

    @Test("preserves a corrupt conversation and continues loading valid history")
    func recoversFromCorruptConversationFile() async throws {
        let temporaryDirectory = try HistoryTemporaryDirectory()
        let store = LocalConversationStore(rootURL: temporaryDirectory.url)
        let damaged = LocalConversation(title: "Damaged conversation")
        let healthy = LocalConversation(title: "Healthy conversation")
        _ = try await store.save(damaged)
        _ = try await store.save(healthy)
        let damagedURL = temporaryDirectory.url.appendingPathComponent("\(damaged.id.uuidString).json")
        try Data("not a conversation".utf8).write(to: damagedURL)

        let snapshot = try await store.load()
        let quarantineURL = temporaryDirectory.url.appendingPathComponent("Quarantine", isDirectory: true)
        let quarantinedFiles = try FileManager.default.contentsOfDirectory(at: quarantineURL, includingPropertiesForKeys: nil)
        let preservedConversation = try Data(contentsOf: try #require(quarantinedFiles.first))

        #expect(snapshot.conversations.map(\.id) == [healthy.id])
        #expect(snapshot.recoveredCorruptFiles == 1)
        #expect(!FileManager.default.fileExists(atPath: damagedURL.path))
        #expect(String(decoding: preservedConversation, as: UTF8.self) == "not a conversation")
    }
}

private final class HistoryTemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Local-MLX-History-Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
