import Foundation
import Testing
@testable import Local_MLX

@Suite("Memory")
struct MemoryTests {
    private func temporaryFile(_ name: String = "memory.json") -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(name)
    }

    @Test("an explicit request is remembered, a question is not", arguments: [
        ("Remember that I use Swift.", "I use Swift."),
        ("retiens que je travaille le matin", "je travaille le matin"),
        ("Recuerda que uso Swift", "uso Swift"),
        ("记住我用 Mac", "我用 Mac"),
        ("Remember when we talked about it?", nil),
        ("How do I remember things?", nil)
    ] as [(String, String?)])
    func explicitFacts(message: String, expected: String?) {
        #expect(MemoryExtractor.explicitFact(in: message) == expected)
    }

    @Test("secrets are never stored", arguments: [
        "my password is hunter2",
        "card 4242 4242 4242 4242",
        "mon mot de passe est soleil",
        "我的密码是 abc"
    ])
    func refusesSecrets(text: String) async throws {
        let store = LocalMemoryStore(fileURL: temporaryFile())
        #expect(try await store.add(text) == false)
        #expect(try await store.entries().isEmpty)
    }

    @Test("a forgotten fact does not come back from another device")
    func deletionWins() async throws {
        let store = LocalMemoryStore(fileURL: temporaryFile())
        try await store.add("Prefers short answers")
        let remote = try await store.document()
        let entry = try #require(remote.entries.first)
        try await store.delete(id: entry.id)
        #expect(try await store.merge(remote).entries.isEmpty)
    }

    @Test("the same fact is kept once")
    func deduplicates() async throws {
        let store = LocalMemoryStore(fileURL: temporaryFile())
        #expect(try await store.add("Uses a Mac"))
        #expect(try await store.add("uses a mac") == false)
    }
}

@Suite("Integrations")
struct IntegrationTests {
    @Test("exported file names are safe and unique per chat")
    func fileNames() {
        let id = UUID(uuidString: "12345678-0000-4000-8000-000000000000")!
        #expect(MarkdownFolderExport.fileName(title: "a/b: c?", id: id) == "a b c (12345678).md")
        #expect(MarkdownFolderExport.fileName(title: "../", id: id) == "Chat (12345678).md")
    }

    @Test("shared text is handed over once")
    func shareInbox() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try LocalMLXShareInbox.save("hello", to: url)
        #expect(LocalMLXShareInbox.take(from: url) == "hello")
        #expect(LocalMLXShareInbox.take(from: url) == nil)
    }

    @Test("reminder dates are read without inventing a time")
    func reminderDates() {
        #expect(AgendaTools.dueComponents("2026-03-04")?.hour == nil)
        #expect(AgendaTools.dueComponents("2026-03-04 09:30")?.minute == 30)
        #expect(AgendaTools.dueComponents("2026-02-30") == nil)
        #expect(AgendaTools.dueComponents("tomorrow") == nil)
    }
}
