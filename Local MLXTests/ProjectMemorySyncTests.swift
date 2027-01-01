import Foundation
import Testing
@testable import Local_MLX

@Suite("Project memory in iCloud")
@MainActor
struct ProjectMemorySyncTests {
    /// One device: its own chats, facts and project settings, all on the same iCloud folder.
    private struct Device {
        let chats: LocalConversationStore
        let memory: LocalMemoryStore
        let projects: ProjectSetupStore
        let service: iCloudConversationSyncService

        func sync(facts: Bool = true) async throws {
            _ = try await service.sync(with: chats)
            if facts { try await service.syncMemories(with: memory) }
            try await service.syncProjectMemory(with: memory, includingFacts: facts)
        }

        func setOwnMemory(_ own: Bool, at date: Date = .now) {
            projects.setSetup(ProjectSetup(usesOwnMemory: own), for: "Thesis", at: date)
        }

        var usesOwnMemory: Bool { projects.setup(for: "Thesis").usesOwnMemory }

        func projectFacts() async throws -> [String] {
            try await memory.store(forProject: "Thesis").entries().map(\.text)
        }

        func addProjectFact(_ text: String) async throws {
            try await memory.store(forProject: "Thesis").add(text)
        }

        func saveChat() async throws {
            _ = try await chats.save(
                LocalConversation(projectName: "Thesis", messages: [ChatMessage(id: UUID(), role: .user, content: "Hi")])
            )
        }
    }

    private let root = FileManager.default.temporaryDirectory
        .appending(path: "ProjectMemorySyncTests-\(UUID().uuidString)")
    private let suite = "ProjectMemorySyncTests.\(UUID().uuidString)"

    private var remote: URL { root.appending(path: "icloud") }

    private func device(_ name: String) throws -> Device {
        let projects = ProjectSetupStore(defaults: try #require(UserDefaults(suiteName: "\(suite).\(name)")))
        return Device(
            chats: LocalConversationStore(rootURL: root.appending(path: "\(name)/history")),
            memory: LocalMemoryStore(fileURL: root.appending(path: "\(name)/memory.json")),
            projects: projects,
            service: iCloudConversationSyncService(remoteDirectory: remote, projects: projects)
        )
    }

    private func cleanUp() {
        for name in ["a", "b"] {
            UserDefaults.standard.removePersistentDomain(forName: "\(suite).\(name)")
        }
        try? FileManager.default.removeItem(at: root)
    }

    private func remoteText(_ file: String) -> String {
        (try? String(contentsOf: remote.appending(path: "Library/\(file)"), encoding: .utf8)) ?? ""
    }

    @Test("the chats of a project bring its memory choice, before the settings arrive")
    func choiceTravelsWithChats() async throws {
        defer { cleanUp() }
        let (a, b) = (try device("a"), try device("b"))
        a.setOwnMemory(true)
        try await a.saveChat()
        _ = try await a.service.sync(with: a.chats)

        _ = try await b.service.sync(with: b.chats)
        #expect(b.usesOwnMemory)
        #expect(try await b.chats.load().conversations.map(\.ownMemorySince) == [nil])
    }

    @Test("chats uploaded before the project got its own memory are marked")
    func marksEarlierChats() async throws {
        defer { cleanUp() }
        let (a, b) = (try device("a"), try device("b"))
        try await a.saveChat()
        _ = try await a.service.sync(with: a.chats)
        a.setOwnMemory(true)
        _ = try await a.service.sync(with: a.chats)

        _ = try await b.service.sync(with: b.chats)
        #expect(b.usesOwnMemory)
    }

    @Test("a later choice to share wins over the mark left on a chat")
    func laterChoiceWins() async throws {
        defer { cleanUp() }
        let (a, b) = (try device("a"), try device("b"))
        a.setOwnMemory(true, at: .now.addingTimeInterval(-60))
        try await a.saveChat()
        try await a.sync()
        a.setOwnMemory(false)
        try await a.sync()

        try await b.sync()
        #expect(!b.usesOwnMemory)
        try await a.sync()
        #expect(!a.usesOwnMemory)
    }

    @Test("project facts reach the other device's project, never its shared memory")
    func factsStayInProject() async throws {
        defer { cleanUp() }
        let (a, b) = (try device("a"), try device("b"))
        a.setOwnMemory(true)
        try await a.addProjectFact("The thesis is about tides")
        try await a.sync()
        try await b.sync()

        #expect(try await b.projectFacts() == ["The thesis is about tides"])
        #expect(try await b.memory.entries().isEmpty)
        #expect(!remoteText("memory.json").contains("tides"))
    }

    @Test("without memory sync, the choice travels and the facts stay")
    func choiceWithoutFacts() async throws {
        defer { cleanUp() }
        let (a, b) = (try device("a"), try device("b"))
        a.setOwnMemory(true)
        try await a.addProjectFact("The thesis is about tides")
        try await a.sync(facts: false)
        try await b.sync(facts: false)

        #expect(b.usesOwnMemory)
        #expect(!remoteText("project-facts.json").contains("tides"))
    }

    /// Both devices hold the same project fact.
    private func pair() async throws -> (Device, Device) {
        let (a, b) = (try device("a"), try device("b"))
        a.setOwnMemory(true, at: .now.addingTimeInterval(-60))
        try await a.addProjectFact("The thesis is about tides")
        try await a.sync()
        try await b.sync()
        #expect(try await b.projectFacts().count == 1)
        return (a, b)
    }

    @Test("a deleted project fact is not brought back by a late device")
    func deletedFactStaysDeleted() async throws {
        defer { cleanUp() }
        let (a, b) = try await pair()
        let store = try await a.memory.store(forProject: "Thesis")
        try await store.delete(id: try #require(try await store.entries().first).id)
        try await a.sync()
        try await b.sync()
        try await a.sync()

        #expect(try await a.projectFacts().isEmpty)
        #expect(try await b.projectFacts().isEmpty)
    }

    @Test("a deleted project takes its facts everywhere, even unsent ones")
    func deletedProjectStaysDeleted() async throws {
        defer { cleanUp() }
        let (a, b) = try await pair()
        try await b.addProjectFact("The defence is in June")
        a.projects.forget("Thesis")
        try await a.memory.forgetProject("Thesis")
        try await a.sync()
        try await b.sync()
        try await a.sync()

        #expect(!b.usesOwnMemory)
        #expect(try await a.projectFacts().isEmpty)
        #expect(try await b.projectFacts().isEmpty)
        #expect(!remoteText("project-facts.json").contains("tides"))
        #expect(!remoteText("project-facts.json").contains("June"))
    }

    @Test("Forget Everything erases project facts everywhere, even unsent ones")
    func forgetEverythingPropagates() async throws {
        defer { cleanUp() }
        let (a, b) = try await pair()
        try await b.addProjectFact("The defence is in June")
        try await a.memory.deleteAll(memorySynced: true)
        try await a.sync()
        try await b.sync()
        try await a.sync()

        #expect(try await a.projectFacts().isEmpty)
        #expect(try await b.projectFacts().isEmpty)
        #expect(!remoteText("project-facts.json").contains("tides"))
        #expect(!remoteText("project-facts.json").contains("June"))

        try await b.addProjectFact("The jury has four members")
        try await b.sync()
        try await a.sync()
        #expect(try await a.projectFacts() == ["The jury has four members"])
    }

    @Test("Forget Everything without memory sync spares the facts this device never saw")
    func forgetEverythingWithoutSync() async throws {
        defer { cleanUp() }
        let (a, b) = try await pair()
        try await b.addProjectFact("The defence is in June")
        try await a.memory.deleteAll()
        try await a.sync()
        try await b.sync()
        try await a.sync()

        #expect(try await a.projectFacts() == ["The defence is in June"])
        #expect(try await b.projectFacts() == ["The defence is in June"])
        #expect(!remoteText("project-facts.json").contains("tides"))
    }

    @Test("a fact deleted before its project went back to shared is removed everywhere")
    func deletionSurvivesBackToShared() async throws {
        defer { cleanUp() }
        let (a, b) = try await pair()
        let store = try await a.memory.store(forProject: "Thesis")
        try await store.delete(id: try #require(try await store.entries().first).id)
        a.setOwnMemory(false)
        try await a.sync()
        try await b.sync()

        #expect(try await b.projectFacts().isEmpty)
        #expect(!remoteText("project-facts.json").contains("tides"))
    }

    @Test("two synced devices stop rewriting what iCloud holds")
    func settles() async throws {
        defer { cleanUp() }
        let (a, b) = (try device("a"), try device("b"))
        // Truncated to milliseconds, this date loses one more each time it is read and written.
        a.setOwnMemory(true, at: Date(timeIntervalSince1970: 1_700_000_000.0024002))
        try await a.saveChat()
        try await a.sync()
        try await b.sync()
        try await a.sync()

        let files = try #require(FileManager.default.enumerator(at: remote, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "json" }
        let past = Date(timeIntervalSince1970: 0)
        for file in files {
            try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: file.path)
        }
        try await b.sync()
        try await a.sync()

        let rewritten = try files.filter {
            try FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date != past
        }
        #expect(rewritten.map(\.lastPathComponent) == [])
    }

    @Test("settings and facts saved by an earlier version are still read and sent")
    func readsOlderData() async throws {
        defer { cleanUp() }
        let older = Data(#"{"schemaVersion":1,"entries":[],"deleted":{}}"#.utf8)
        #expect(try JSONDecoder().decode(MemoryDocument.self, from: older).forgottenAt == nil)

        let defaults = try #require(UserDefaults(suiteName: "\(suite).a"))
        defaults.set(Data(#"{"Thesis":{"skillIDs":[],"usesOwnMemory":true}}"#.utf8), forKey: "projectSetups.v1")
        let (a, b) = (try device("a"), try device("b"))
        try await a.sync()
        try await b.sync()
        #expect(b.usesOwnMemory)
    }
}
