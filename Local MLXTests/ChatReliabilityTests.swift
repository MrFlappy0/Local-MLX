import Foundation
import Testing
@testable import Local_MLX

@Suite("Chat reliability")
struct ChatReliabilityTests {
    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    @Test("versions that differ only in settings stay one chat")
    func metadataOnlyDifference() throws {
        let message = ChatMessage(id: UUID(), role: .user, content: "Hello")
        let date = Date(timeIntervalSince1970: 1_000)
        let local = LocalConversation(title: "Greeting", createdAt: date, updatedAt: date, messages: [message])
        var remote = local
        remote.isPinned = true

        let result = try ConversationSyncMerger.merge(local: [local], remote: [remote])
        #expect(result.conflictCopies.isEmpty)
        #expect(result.merged.count == 1)
    }

    @Test("archiving is saved, hides the chat from the sidebar and can be undone")
    func archive() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalConversationStore(rootURL: directory)
        let chat = LocalConversation(title: "Old chat", messages: [])
        try await store.save(chat)

        try await store.setArchived(true, id: chat.id)
        let archived = try await store.list().conversations
        #expect(archived.map(\.archived) == [true])
        #expect(SidebarChatLists(conversations: archived, createdProjects: []).recents.isEmpty)

        try await store.setArchived(false, id: chat.id)
        let restored = try await store.list().conversations
        #expect(SidebarChatLists(conversations: restored, createdProjects: []).recents.count == 1)
    }

    @Test("a request to remember is heard after another sentence", arguments: [
        ("Thanks. Remember that I live in Lyon.", "I live in Lyon."),
        ("Bonjour, et retiens que je travaille le soir", "je travaille le soir"),
        ("I can't remember that film.", nil),
        ("Great. Remember that time we went to Rome.", nil),
        ("Here is the report.\nPlease remember that the office closes Friday", nil),
        ("Note this. Remember that the office closes. Then summarise it.", nil)
    ] as [(String, String?)])
    func trailingRequest(message: String, expected: String?) {
        #expect(MemoryExtractor.explicitFact(in: message) == expected)
    }

    @Test("a damaged memory file is set aside and new facts are saved")
    func damagedMemory() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("memory.json")
        try Data("not json".utf8).write(to: file)

        let store = LocalMemoryStore(fileURL: file)
        #expect(try await store.add("Uses a Mac"))
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.contains { $0.contains("damaged-") })

        try await store.deleteAll()
        let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(!remaining.contains { $0.contains("damaged-") })
    }

    @Test("a saved fact reaches the text given to the model")
    func savedFactReachesPrompt() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalMemoryStore(fileURL: directory.appendingPathComponent("memory.json"))
        try await store.add("Prefers metric units")

        let addendum = MemoryExtractor.addendum(for: try await store.entries(), characterBudget: 2_000)
        #expect(addendum.contains("Prefers metric units"))
    }
}
