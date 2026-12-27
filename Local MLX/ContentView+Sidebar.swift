import SwiftUI

/// Chat and settings sidebars, with their conversation and project rows.
extension ContentView {
    private var filteredRecentConversations: [ConversationSummary] {
        let query = sidebarSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        var source = chatViewModel.recentConversations
        // A filter on a project that lost its last chat would hide everything with no way back.
        if let selectedProjectFilter, availableProjects.contains(selectedProjectFilter) {
            source = source.filter { $0.normalizedProjectName == selectedProjectFilter }
        }
        guard !query.isEmpty else { return Array(source.prefix(20)) }
        return source.filter {
            $0.title.localizedStandardContains(query)
                || $0.preview.localizedStandardContains(query)
                || ($0.normalizedProjectName?.localizedStandardContains(query) ?? false)
        }
    }

    private var isSettingsArea: Bool {
        coordinator.selectedSection?.isSettingsArea ?? false
    }

    var appSidebar: some View {
        Group {
            if isSettingsArea && !isCompact {
                settingsSidebar
            } else {
                chatSidebar
            }
        }
        .navigationSplitViewColumnWidth(min: 224, ideal: 252)
    }

    private var isCompact: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var chatSidebar: some View {
        // Filtered once per redraw: a search reads the last message of every chat.
        let shown = filteredRecentConversations
        let pinnedConversations = shown.filter(\.pinned)
        let unpinnedConversations = shown.filter { !$0.pinned }
        return List {
            // New projects are assigned from a chat's context menu until one exists.
            if !availableProjects.isEmpty {
                Section {
                    ForEach(availableProjects, id: \.self) { project in
                        projectRow(project)
                    }
                    sidebarAction("New Project", symbol: "plus") {
                        guard let active = activeSavedConversation else { return }
                        beginProjectAssignment(active)
                    }
                    .disabled(activeSavedConversation == nil)
                    .help("Assign the current chat to a new project")
                } header: {
                    sidebarGroupHeader("Projects")
                }
            }

            if !pinnedConversations.isEmpty {
                Section {
                    ForEach(pinnedConversations) { conversation in
                        sidebarConversationRow(conversation)
                    }
                } header: {
                    sidebarGroupHeader("Pinned")
                }
            }

            Section {
                if !isCompact {
                    sidebarAction("New Chat", symbol: "square.and.pencil", action: startNewChat)
                        .disabled(chatViewModel.isLoadingModel || chatViewModel.isResettingConversation)
                }

                if unpinnedConversations.isEmpty && pinnedConversations.isEmpty {
                    Text(sidebarSearch.isEmpty ? "No chats yet" : "No Matching Conversations")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(ConversationDateGroup.sections(for: unpinnedConversations)) { section in
                        sidebarGroupHeader(section.group.title)
                            .padding(.top, 8)
                            .listRowSeparator(.hidden)
                        ForEach(section.conversations) { conversation in
                            sidebarConversationRow(conversation)
                        }
                    }
                    sidebarAction("All History", symbol: "clock.arrow.circlepath") {
                        coordinator.selectedSection = .history
                        isCompactDrawerPresented = false
                    }
                }
            } header: {
                sidebarGroupHeader("Chats")
            }
        }
        .listStyle(.sidebar)
        .listItemTint(.monochrome)
        .searchable(text: $sidebarSearch, placement: .sidebar, prompt: "Search")
        #if os(macOS)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            sidebarFooter
        }
        #else
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isCompact {
                sidebarFooter
            }
        }
        #endif
    }

    private var settingsSidebar: some View {
        List {
            sidebarAction("App", symbol: "arrow.left") {
                coordinator.selectedSection = .chat
            }
            .help("Back to the chat")

            ForEach(SettingsGroup.all) { group in
                Section {
                    ForEach(group.destinations) { destination in
                        settingsRow(destination)
                    }
                } header: {
                    sidebarGroupHeader(group.title)
                }
            }
        }
        .listStyle(.sidebar)
        .listItemTint(.monochrome)
    }

    private var sidebarFooter: some View {
        HStack(spacing: 0) {
            Button {
                coordinator.settingsCategory = .general
                coordinator.selectedSection = .settings
            } label: {
                Label("Settings", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isICloudSyncEnabled {
                SyncStatusButton(coordinator: coordinator)
                    .padding(.trailing, 14)
            }
        }
    }

    private func settingsRow(_ destination: SettingsDestination) -> some View {
        let current = SettingsDestination.current(
            section: coordinator.selectedSection,
            category: coordinator.settingsCategory
        )
        let isSelected = current == destination
        return Button {
            switch destination {
            case .category(let category):
                coordinator.settingsCategory = category
                coordinator.selectedSection = .settings
            case .section(let section):
                coordinator.selectedSection = section
            }
        } label: {
            Label {
                Text(destination.title)
            } icon: {
                SettingsIconTile(destination: destination)
            }
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.leading, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                .fill(isSelected ? LocalMLXTheme.accent : .clear)
                .padding(.horizontal, 8)
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func sidebarAction(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func projectRow(_ project: String) -> some View {
        let isSelected = selectedProjectFilter == project
        let cannotStartChat = chatViewModel.isLoadingModel || chatViewModel.isResettingConversation
        return HStack(spacing: 4) {
            Button {
                selectedProjectFilter = isSelected ? nil : project
            } label: {
                Label(project, systemImage: isSelected ? "folder.fill" : "folder")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            Button {
                startNewChat(inProject: project)
            } label: {
                Label("New Chat in Project", systemImage: "square.and.pencil")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 28, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(cannotStartChat)
            .help("New Chat in Project")
        }
        .listRowBackground(isSelected ? LocalMLXTheme.accentWash : Color.clear)
        .contextMenu {
            Button("New Chat in Project", systemImage: "square.and.pencil") {
                startNewChat(inProject: project)
            }
            .disabled(cannotStartChat)
        }
    }

    private var activeSavedConversation: ConversationSummary? {
        chatViewModel.recentConversations.first { $0.id == chatViewModel.activeConversationID }
    }

    private func beginProjectAssignment(_ conversation: ConversationSummary) {
        projectDraft = conversation.normalizedProjectName ?? ""
        projectInstructionDraft = conversation.normalizedProjectName.flatMap { ProjectInstructionStore().instruction(for: $0) } ?? ""
        projectSetupDraft = conversation.normalizedProjectName.map { ProjectSetupStore().setup(for: $0) } ?? ProjectSetup()
        projectWorkspaces = nil
        conversationForProject = conversation
    }

    /// One tap for a recurring job: a new chat with the project's instruction, skills and workspace.
    private func startNewChat(inProject project: String) {
        isCompactDrawerPresented = false
        coordinator.selectedSection = .chat
        Task { await chatViewModel.newConversation(inProject: project) }
    }

    func startNewChat() {
        isCompactDrawerPresented = false
        Task { await coordinator.startNewConversation() }
    }

    /// One header style for every sidebar group.
    private func sidebarGroupHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(LocalMLXTheme.Typography.sectionLabel)
            .foregroundStyle(.primary.opacity(0.75))
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }

    private func sidebarConversationRow(_ conversation: ConversationSummary) -> some View {
        Button {
            coordinator.openConversation(conversation)
            isCompactDrawerPresented = false
        } label: {
            HStack(spacing: 8) {
                Image(systemName: conversation.pinned ? "pin.fill" : "bubble.left")
                    .font(.caption)
                    .foregroundStyle(
                        conversation.id == chatViewModel.activeConversationID
                            ? LocalMLXTheme.accent
                            : (conversation.pinned ? .orange : .secondary)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(conversation.title)
                            .font(.subheadline)
                            .lineLimit(1)
                        if conversation.syncConflictOriginalID != nil {
                            Text("Conflict copy")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.12), in: Capsule())
                        }
                    }
                    HStack(spacing: 6) {
                        if let project = conversation.normalizedProjectName {
                            Text(project)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(LocalMLXTheme.accent)
                                .lineLimit(1)
                        }
                        if let modelName = conversation.modelName {
                            Text(modelName)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(
            conversation.id == chatViewModel.activeConversationID
                ? LocalMLXTheme.accentWash
                : Color.clear
        )
        .swipeActions(edge: .leading) {
            Button(
                conversation.pinned ? "Unpin" : "Pin",
                systemImage: conversation.pinned ? "pin.slash" : "pin"
            ) {
                Task { await chatViewModel.togglePin(for: conversation) }
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                conversationToDelete = conversation
            }
        }
        .contextMenu {
            if conversation.syncConflictOriginalID != nil {
                Button("Keep as Separate Chat", systemImage: "checkmark.circle") {
                    Task { await chatViewModel.resolveConflictCopy(conversation) }
                }
                Divider()
            }
            Button(
                conversation.pinned ? "Unpin" : "Pin",
                systemImage: conversation.pinned ? "pin.slash" : "pin"
            ) {
                Task { await chatViewModel.togglePin(for: conversation) }
            }
            Button("Assign Project", systemImage: "folder") {
                beginProjectAssignment(conversation)
            }
            if conversation.normalizedProjectName != nil {
                Button("Remove from Project", systemImage: "folder.badge.minus") {
                    Task { await chatViewModel.setProjectName(nil, for: conversation) }
                }
            }
            Divider()
            Button("Rename", systemImage: "pencil") {
                renameDraft = conversation.title
                conversationToRename = conversation
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                conversationToDelete = conversation
            }
        }
    }
}
