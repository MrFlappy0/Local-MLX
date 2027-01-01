import Foundation
import Testing
@testable import Local_MLX

@Suite("Project memory")
@MainActor
struct ProjectMemoryTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "ProjectMemoryTests-\(UUID().uuidString)")
    private let suite = "ProjectMemoryTests.\(UUID().uuidString)"

    private func makeViewModel(engine: FakeChatEngine = FakeChatEngine()) throws -> LocalChatViewModel {
        let viewModel = LocalChatViewModel(
            engine: engine,
            conversationStore: LocalConversationStore(rootURL: directory.appending(path: "history")),
            dependencies: .isolated(in: directory)
        )
        let defaults = try #require(UserDefaults(suiteName: suite))
        viewModel.projectInstructionStore = ProjectInstructionStore(defaults: defaults)
        viewModel.projectSetupStore = ProjectSetupStore(defaults: defaults)
        return viewModel
    }

    private func cleanUp() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    @Test("a setup saved before the memory choice existed shares the memory")
    func decodesOlderSetup() throws {
        let older = Data(#"{"skillIDs":[]}"#.utf8)
        let setup = try JSONDecoder().decode(ProjectSetup.self, from: older)
        #expect(!setup.usesOwnMemory)
        #expect(setup.isEmpty)
        #expect(!ProjectSetup(usesOwnMemory: true).isEmpty)
    }

    @Test("a project with its own memory neither reads nor writes the shared one")
    func isolatesProjectFacts() async throws {
        defer { cleanUp() }
        let viewModel = try makeViewModel()
        viewModel.projectSetupStore.setSetup(ProjectSetup(usesOwnMemory: true), for: "Thesis")
        try await viewModel.memoryStore.add("I live in Lyon")

        await viewModel.newConversation(inProject: "Thesis")
        await viewModel.remember("The thesis is about tides")
        #expect(viewModel.memories.map(\.text) == ["The thesis is about tides"])
        #expect(try await viewModel.memoryStore.entries().map(\.text) == ["I live in Lyon"])

        await viewModel.newConversation()
        await viewModel.refreshMemories()
        #expect(viewModel.memories.map(\.text) == ["I live in Lyon"])
    }

    @Test("a project that shares memory reads the shared facts")
    func sharesByDefault() async throws {
        defer { cleanUp() }
        let viewModel = try makeViewModel()
        try await viewModel.memoryStore.add("I live in Lyon")

        await viewModel.newConversation(inProject: "Trip")
        await viewModel.refreshMemories()
        #expect(viewModel.memories.map(\.text) == ["I live in Lyon"])
    }

    @Test("undoing a saved fact removes it from the project, after the chat was left")
    func undoesWhereWritten() async throws {
        defer { cleanUp() }
        let viewModel = try makeViewModel()
        viewModel.projectSetupStore.setSetup(ProjectSetup(usesOwnMemory: true), for: "Thesis")
        await viewModel.newConversation(inProject: "Thesis")
        await viewModel.remember("The thesis is about tides")
        let entry = try #require(viewModel.newlyRemembered)

        await viewModel.newConversation()
        await viewModel.forgetMemory(id: entry.id)
        let project = try await viewModel.memoryStore.store(forProject: "Thesis")
        #expect(try await project.entries().isEmpty)
    }

    @Test("a chat left while it is answered keeps its fact in the project")
    func keepsProjectFactWhenChatIsLeft() async throws {
        defer { cleanUp() }
        let engine = FakeChatEngine()
        let viewModel = try makeViewModel(engine: engine)
        viewModel.projectSetupStore.setSetup(ProjectSetup(usesOwnMemory: true), for: "Thesis")
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: directory)
        await viewModel.newConversation(inProject: "Thesis")
        // Leaving a chat clears its project before the reply has ended.
        await engine.setBeforeReply { @MainActor in viewModel.pendingProjectName = nil }
        await viewModel.send("Remember that the thesis is about tides")

        // The fact is saved after the turn, by a task of its own.
        let project = try await viewModel.memoryStore.store(forProject: "Thesis")
        for _ in 0..<250 {
            if try await !project.entries().isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try await project.entries().count == 1)
        #expect(try await viewModel.memoryStore.entries().isEmpty)
    }

    @Test("a fact from a project that no longer keeps its own memory is dropped, not shared")
    func dropsFactOfDeletedProject() async throws {
        defer { cleanUp() }
        let viewModel = try makeViewModel()
        // Deleting a project clears its setup while the fact is still being looked for.
        await viewModel.captureMemory(from: "Remember that the thesis is about tides", ownMemoryProject: "Thesis")
        #expect(try await viewModel.memoryStore.entries().isEmpty)
        let project = try await viewModel.memoryStore.store(forProject: "Thesis")
        #expect(try await project.entries().isEmpty)
    }

    @Test("a fact from a chat whose project got its own memory mid-reply is dropped, not shared")
    func dropsFactOfProjectTurnedOwn() async throws {
        defer { cleanUp() }
        let viewModel = try makeViewModel()
        // Sent while the project shared the memory; iCloud or the settings changed that since.
        viewModel.projectSetupStore.setSetup(ProjectSetup(usesOwnMemory: true), for: "Thesis")
        await viewModel.captureMemory(
            from: "Remember that the thesis is about tides", ownMemoryProject: nil, chatProject: "Thesis"
        )
        #expect(try await viewModel.memoryStore.entries().isEmpty)
    }

    @Test("deleting a project or forgetting everything erases project facts")
    func erasesProjectFacts() async throws {
        defer { cleanUp() }
        let shared = LocalMemoryStore(fileURL: directory.appending(path: "memory.json"))
        let thesis = try await shared.store(forProject: "Thesis")
        let trip = try await shared.store(forProject: "Trip / 2027")
        try await thesis.add("The thesis is about tides")
        try await trip.add("We leave in May")

        try await shared.forgetProject("Thesis")
        #expect(try await thesis.entries().isEmpty)
        #expect(try await trip.entries().count == 1)

        try await shared.deleteAll()
        #expect(try await trip.entries().isEmpty)
    }
}
