import Foundation
import Testing
@testable import Local_MLX

@Suite("Project instructions")
struct ProjectInstructionTests {
    @Test("stores, trims and clears a project instruction")
    func storesInstruction() throws {
        let defaults = try #require(UserDefaults(suiteName: "ProjectInstructionTests.\(UUID().uuidString)"))
        let store = ProjectInstructionStore(defaults: defaults)
        #expect(store.instruction(for: "Docs") == nil)
        store.setInstruction("  Answer briefly.  ", for: " Docs ")
        #expect(store.instruction(for: "Docs") == "Answer briefly.")
        store.setInstruction("", for: "Docs")
        #expect(store.instruction(for: "Docs") == nil)
    }

    @Test("applies a project instruction only to chats that have none")
    func appliesOnlyWhenEmpty() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectInstructionTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalConversationStore(rootURL: directory)
        let empty = LocalConversation(title: "A", messages: [ChatMessage(id: UUID(), role: .user, content: "x")])
        let own = LocalConversation(title: "B", systemInstruction: "Keep mine.", messages: [ChatMessage(id: UUID(), role: .user, content: "y")])
        _ = try await store.save(empty)
        _ = try await store.save(own)
        let first = try await store.applyDefaultSystemInstruction("Project rule", id: empty.id)
        let second = try await store.applyDefaultSystemInstruction("Project rule", id: own.id)
        #expect(first.systemInstruction == "Project rule")
        #expect(second.systemInstruction == "Keep mine.")
    }

    @Test("reads a conversation saved before projects existed")
    func readsLegacyConversation() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","createdAt":0,"updatedAt":0,"title":"Old","messages":[]}
        """
        let decoder = JSONDecoder()
        let conversation = try decoder.decode(LocalConversation.self, from: Data(json.utf8))
        #expect(conversation.projectName == nil)
        #expect(conversation.systemInstruction == nil)
    }
}
