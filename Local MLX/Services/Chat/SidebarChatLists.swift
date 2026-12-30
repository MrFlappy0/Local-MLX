import Foundation

/// How the chats are laid out in the sidebar: pinned ones, then by project, then the rest.
nonisolated struct SidebarChatLists {
    struct Project: Identifiable {
        let name: String
        let chats: [ConversationSummary]
        var id: String { name }
    }

    static let recentLimit = 30

    let pinned: [ConversationSummary]
    let projects: [Project]
    let recents: [ConversationSummary]

    /// - Parameter createdProjects: projects made before any chat was put in them.
    init(conversations: [ConversationSummary], createdProjects: [String]) {
        let shown = conversations.filter { !$0.archived }
        let unpinned = shown.filter { !$0.pinned }
        let byProject = Dictionary(grouping: unpinned.filter { $0.normalizedProjectName != nil }) {
            $0.normalizedProjectName ?? ""
        }
        pinned = shown.filter(\.pinned)
        projects = Self.projectNames(conversations: conversations, createdProjects: createdProjects).map {
            Project(name: $0, chats: byProject[$0] ?? [])
        }
        recents = Array(unpinned.filter { $0.normalizedProjectName == nil }.prefix(Self.recentLimit))
    }

    static func projectNames(conversations: [ConversationSummary], createdProjects: [String]) -> [String] {
        let names = Set(conversations.compactMap(\.normalizedProjectName) + createdProjects)
        return names.filter { !$0.isEmpty }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func matches(_ conversations: [ConversationSummary], query: String) -> [ConversationSummary] {
        conversations.filter {
            $0.title.localizedStandardContains(query)
                || $0.preview.localizedStandardContains(query)
                || ($0.normalizedProjectName?.localizedStandardContains(query) ?? false)
        }
    }

    /// Title, preview and project matches first, then the chats that only match inside their messages,
    /// so that rows already on screen do not move when the second group arrives.
    static func results(
        _ conversations: [ConversationSummary],
        query: String,
        fullTextMatches: Set<UUID>
    ) -> [ConversationSummary] {
        let conversations = conversations.filter { !$0.archived }
        let immediate = matches(conversations, query: query)
        let listed = Set(immediate.map(\.id))
        return immediate + conversations.filter { fullTextMatches.contains($0.id) && !listed.contains($0.id) }
    }
}

/// What the project sheet was opened for.
nonisolated enum ProjectSheetTarget: Identifiable {
    case assign(ConversationSummary)
    case create
    case edit(String)

    var id: String {
        switch self {
        case .assign(let conversation): "assign-\(conversation.id.uuidString)"
        case .create: "create"
        case .edit(let name): "edit-\(name)"
        }
    }
}
