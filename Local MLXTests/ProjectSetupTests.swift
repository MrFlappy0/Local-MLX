import Foundation
import Testing
@testable import Local_MLX

@Suite("Project setup")
@MainActor
struct ProjectSetupTests {
    /// Stores of their own, removed with the test.
    @MainActor
    private struct Scratch {
        let suite = "ProjectSetupTests.\(UUID().uuidString)"
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "ProjectSetupTests-\(UUID().uuidString)")

        func makeViewModel() throws -> LocalChatViewModel {
            let viewModel = LocalChatViewModel(
                conversationStore: LocalConversationStore(rootURL: directory.appending(path: "history")),
                dependencies: .isolated(in: directory)
            )
            let defaults = try #require(UserDefaults(suiteName: suite))
            viewModel.projectInstructionStore = ProjectInstructionStore(defaults: defaults)
            viewModel.projectSetupStore = ProjectSetupStore(defaults: defaults)
            return viewModel
        }

        func remove() {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private let firstSkill = LocalSkillBuiltIns.all[0].id
    private let secondSkill = LocalSkillBuiltIns.all[1].id

    private func userMessage() -> ChatMessage {
        ChatMessage(id: UUID(), role: .user, content: "Hello")
    }

    @Test("stores, normalizes and clears a setup")
    func storesSetup() throws {
        let suite = "ProjectSetupTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProjectSetupStore(defaults: defaults)
        #expect(store.setup(for: "Docs").isEmpty)

        let setup = ProjectSetup(skillIDs: [firstSkill], workspaceID: UUID())
        store.setSetup(setup, for: " Docs ")
        #expect(store.setup(for: "Docs") == setup)

        store.setSetup(ProjectSetup(), for: "Docs")
        #expect(store.setup(for: "Docs").isEmpty)
    }

    @Test("a new project chat gets the setup and is saved under the project")
    func startsProjectChat() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let viewModel = try scratch.makeViewModel()
        let workspace = try await viewModel.documentStore.createWorkspace(named: "Articles")
        viewModel.projectInstructionStore.setInstruction("Project rule", for: "Docs")
        viewModel.projectSetupStore.setSetup(
            ProjectSetup(skillIDs: [firstSkill], workspaceID: workspace.id),
            for: "Docs"
        )

        await viewModel.newConversation(inProject: "Docs")
        #expect(viewModel.currentSystemInstruction == "Project rule")
        #expect(viewModel.activeSkillIDs == [firstSkill])
        #expect(viewModel.activeToolWorkspaceID == workspace.id)

        viewModel.messages = [userMessage()]
        #expect(await viewModel.saveCurrentConversationIfNeeded())
        let saved = try #require(try await viewModel.conversationStore.readConversation(id: viewModel.conversationID))
        #expect(saved.projectName == "Docs")
        #expect(saved.systemInstruction == "Project rule")
        #expect(saved.activeSkillIDs == [firstSkill])
    }

    @Test("leaving a project gives back the workspace chosen before")
    func restoresPreviousWorkspace() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let viewModel = try scratch.makeViewModel()
        let mine = try await viewModel.documentStore.createWorkspace(named: "Mine")
        let articles = try await viewModel.documentStore.createWorkspace(named: "Articles")
        viewModel.projectSetupStore.setSetup(ProjectSetup(workspaceID: articles.id), for: "Docs")
        viewModel.setActiveToolWorkspace(id: mine.id, name: mine.name)

        await viewModel.newConversation(inProject: "Docs")
        #expect(viewModel.activeToolWorkspaceID == articles.id)

        await viewModel.newConversation()
        #expect(viewModel.activeToolWorkspaceID == mine.id)
        #expect(viewModel.activeToolWorkspaceName == "Mine")
    }

    @Test("opening a saved project chat turns its workspace on")
    func appliesWorkspaceOnOpen() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let viewModel = try scratch.makeViewModel()
        let workspace = try await viewModel.documentStore.createWorkspace(named: "Articles")
        viewModel.projectSetupStore.setSetup(ProjectSetup(workspaceID: workspace.id), for: "Docs")
        let chat = try await viewModel.conversationStore.save(
            LocalConversation(title: "A", projectName: "Docs", messages: [userMessage()])
        )

        await viewModel.openConversation(chat)
        #expect(viewModel.activeToolWorkspaceID == workspace.id)
    }

    @Test("a skill or workspace that no longer exists is ignored")
    func ignoresMissingReferences() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let viewModel = try scratch.makeViewModel()
        viewModel.projectSetupStore.setSetup(
            ProjectSetup(skillIDs: [UUID(), firstSkill], workspaceID: UUID()),
            for: "Docs"
        )

        await viewModel.newConversation(inProject: "Docs")
        #expect(viewModel.activeSkillIDs == [firstSkill])
        #expect(viewModel.activeToolWorkspaceID == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("assigning a project keeps a chat's own skills and instruction")
    func keepsOwnSettings() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let viewModel = try scratch.makeViewModel()
        let own = try await viewModel.conversationStore.save(LocalConversation(
            title: "Own",
            systemInstruction: "Keep mine.",
            activeSkillIDs: [secondSkill],
            messages: [userMessage()]
        ))
        let bare = try await viewModel.conversationStore.save(
            LocalConversation(title: "Bare", messages: [userMessage()])
        )
        let setup = ProjectSetup(skillIDs: [firstSkill])

        for chat in [own, bare] {
            await viewModel.assignProject("Docs", instruction: "Project rule", setup: setup, for: ConversationSummary(chat))
        }

        let kept = try #require(try await viewModel.conversationStore.readConversation(id: own.id))
        #expect(kept.systemInstruction == "Keep mine.")
        #expect(kept.activeSkillIDs == [secondSkill])
        let filled = try #require(try await viewModel.conversationStore.readConversation(id: bare.id))
        #expect(filled.systemInstruction == "Project rule")
        #expect(filled.activeSkillIDs == [firstSkill])

        await viewModel.setProjectName(nil, for: ConversationSummary(filled))
        let removed = try #require(try await viewModel.conversationStore.readConversation(id: bare.id))
        #expect(removed.projectName == nil)
        #expect(removed.activeSkillIDs == [firstSkill])
    }
}
