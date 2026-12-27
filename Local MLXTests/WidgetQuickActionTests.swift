import Foundation
import Testing
@testable import Local_MLX

@Suite("Widget links")
struct LocalMLXDeepLinkTests {
    @Test("every link the widgets build reads back", arguments: [
        LocalMLXDeepLink.chat, .newChat, .models, .documents, .history, .settings, .conversation(UUID()),
    ])
    func roundTrip(link: LocalMLXDeepLink) throws {
        let url = try #require(link.url)
        #expect(LocalMLXDeepLink(url: url) == link)
    }

    @Test("anything else is ignored", arguments: [
        "https://chat",
        "localmlx://",
        "localmlx://talk",
        "localmlx://summarize-clipboard",
        "localmlx://new-chat?prompt=hello",
        "localmlx://new-chat#send",
        "localmlx://user@chat",
        "localmlx://chat:80",
        "localmlx://models/extra",
        "localmlx://conversation",
        "localmlx://conversation/not-an-id",
        "localmlx://conversation/6F9619FF-8B86-D011-B42D-00CF4FC964FF/send",
    ])
    func rejects(text: String) throws {
        let url = try #require(URL(string: text))
        #expect(LocalMLXDeepLink(url: url) == nil)
    }
}

@Suite("Widget snapshot")
struct LocalMLXWidgetSnapshotTests {
    private func summary(_ title: String, project: String? = nil, pinned: Bool = false) -> ConversationSummary {
        ConversationSummary(LocalConversation(title: title, isPinned: pinned, projectName: project))
    }

    @Test("lists recent, pinned and project chats")
    func lists() {
        let lists = LocalMLXWidgetChatLists(
            conversations: [summary("A", pinned: true), summary("B", project: "Work"), summary("C")],
            createdProjects: ["Empty"]
        )
        #expect(lists.recent.map(\.title) == ["A", "B", "C"])
        #expect(lists.pinned.map(\.title) == ["A"])
        #expect(lists.projects.map(\.name) == ["Empty", "Work"])
        #expect(lists.projects.last?.conversations.map(\.title) == ["B"])
    }

    @Test("the app lock leaves every title and project name out")
    func lockRedacts() throws {
        let lists = LocalMLXWidgetChatLists(
            conversations: [summary("Secret title", project: "Secret project", pinned: true)],
            createdProjects: []
        )
        let snapshot = LocalMLXWidgetSnapshot(
            activeModelName: nil,
            modelStatus: "Ready",
            isGenerating: false,
            lastTokensPerSecond: nil,
            loadedModelMemoryBytes: nil,
            recentConversations: lists.recent,
            pinnedConversations: lists.pinned,
            projects: lists.projects,
            isLocked: true,
            updatedAt: .now
        )
        let stored = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
        #expect(!stored.contains("Secret"))
    }

    @Test("a snapshot from an earlier version still reads")
    func readsEarlierSnapshot() throws {
        let data = Data(#"{"modelStatus":"Ready","isGenerating":false,"recentConversations":[],"updatedAt":0}"#.utf8)
        let snapshot = try JSONDecoder().decode(LocalMLXWidgetSnapshot.self, from: data)
        #expect(snapshot.pinnedConversations.isEmpty)
        #expect(snapshot.projects.isEmpty)
        #expect(!snapshot.isLocked)
    }
}

private struct UnlockingAuthenticator: DeviceAuthenticating {
    func isAvailable() -> Bool { true }
    func authenticate(reason: String) async -> Bool { true }
}

@MainActor
@Suite("Quick actions")
struct QuickActionTests {
    private func coordinator(clipboard: String?, lock: AppLock? = nil) -> AppCoordinator {
        let root = FileManager.default.temporaryDirectory.appending(path: "LocalMLXTests-\(UUID().uuidString)")
        let store = LocalConversationStore(rootURL: root)
        let coordinator = AppCoordinator(
            modelLibrary: LocalModelLibrary(previewModels: []),
            conversationStore: store,
            chatViewModel: LocalChatViewModel(conversationStore: store, dependencies: .scratch),
            dependencies: .scratch,
            appLock: lock ?? AppLock(authenticator: UnlockingAuthenticator(), isEnabled: false)
        )
        coordinator.readClipboard = { clipboard }
        coordinator.showMainWindow = {}
        return coordinator
    }

    @Test("summarizing the clipboard fills the composer and sends nothing")
    func summarizeDoesNotSend() async {
        let coordinator = coordinator(clipboard: "A long article.")

        await coordinator.performQuickAction(.summarizeClipboard)

        #expect(coordinator.pendingPromptDraft == QuickTextAction.summarize.prompt(for: "A long article."))
        #expect(coordinator.chatViewModel.messages.isEmpty)
    }

    @Test("a locked app holds the action and reads nothing until it is unlocked")
    func waitsForUnlock() async {
        let lock = AppLock(authenticator: UnlockingAuthenticator(), isEnabled: true)
        let coordinator = coordinator(clipboard: "Private text.", lock: lock)

        await coordinator.performQuickAction(.summarizeClipboard)
        #expect(coordinator.pendingQuickAction == .summarizeClipboard)
        #expect(coordinator.pendingPromptDraft == nil)

        await lock.unlock(reason: "")
        await coordinator.quickActionTask?.value
        #expect(coordinator.pendingQuickAction == nil)
        #expect(coordinator.pendingPromptDraft?.contains("Private text.") == true)
    }
}
