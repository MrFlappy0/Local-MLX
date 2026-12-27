import Foundation

/// Serializes widget snapshot encoding and UserDefaults persistence off the main actor.
actor WidgetSnapshotPublisher {
    private var pendingSnapshot: LocalMLXWidgetSnapshot?
    private var flushTask: Task<Void, Never>?

    func enqueue(_ snapshot: LocalMLXWidgetSnapshot) {
        pendingSnapshot = snapshot
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            // Coalesce rapid updates (start/stop/metrics) into a single off-main-actor write.
            try? await Task.sleep(for: .milliseconds(80))
            await self?.flush()
        }
    }

    private func flush() {
        flushTask = nil
        guard let snapshot = pendingSnapshot else { return }
        pendingSnapshot = nil
        LocalMLXWidgetSnapshotStore.save(snapshot)
    }
}

/// The chats a widget can be asked to list.
nonisolated struct LocalMLXWidgetChatLists: Equatable, Sendable {
    let recent: [LocalMLXWidgetConversationSummary]
    let pinned: [LocalMLXWidgetConversationSummary]
    let projects: [LocalMLXWidgetProject]

    /// - Parameters:
    ///   - conversations: the most recently changed first.
    ///   - createdProjects: projects made before any chat was put in them.
    init(conversations: [ConversationSummary], createdProjects: [String]) {
        let limit = LocalMLXWidgetSnapshot.chatLimit
        func shared(_ chats: [ConversationSummary]) -> [LocalMLXWidgetConversationSummary] {
            chats.prefix(limit).map {
                LocalMLXWidgetConversationSummary(
                    id: $0.id,
                    title: String($0.title.prefix(120)),
                    updatedAt: $0.updatedAt,
                    modelName: $0.modelName
                )
            }
        }
        let byProject = Dictionary(grouping: conversations) { $0.normalizedProjectName ?? "" }
        recent = shared(conversations)
        pinned = shared(conversations.filter(\.pinned))
        projects = SidebarChatLists.projectNames(conversations: conversations, createdProjects: createdProjects)
            .prefix(LocalMLXWidgetSnapshot.projectLimit)
            .map { LocalMLXWidgetProject(name: $0, conversations: shared(byProject[$0] ?? [])) }
    }

    /// The names the sidebar keeps, one per line.
    static func createdProjects(in defaults: UserDefaults = .standard) -> [String] {
        (defaults.string(forKey: "localMLX.createdProjects") ?? "").split(separator: "\n").map(String.init)
    }
}
