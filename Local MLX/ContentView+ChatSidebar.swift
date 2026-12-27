import SwiftUI

/// The chat history: pinned chats, projects that open on their own chats, then recent chats.
extension ContentView {
    var chatSidebar: some View {
        let query = sidebarSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return SidebarSearchScope(query: query, store: coordinator.conversationStore) { hits, isSearching in
            chatList(query: query, hits: hits, isSearching: isSearching)
        }
    }

    private func chatList(query: String, hits: SidebarSearchHits, isSearching: Bool) -> some View {
        let conversations = chatViewModel.recentConversations
        // A search looks through every chat, so it replaces the sections.
        let results = query.isEmpty
            ? []
            : SidebarChatLists.results(conversations, query: query, fullTextMatches: hits.matches)
        let lists = SidebarChatLists(conversations: conversations, createdProjects: createdProjects)
        let list = List {
            if !query.isEmpty {
                ForEach(results) { chatRow($0, snippet: hits.snippets[$0.id]) }
                if isSearching {
                    sidebarPlaceholder("Searching…")
                } else if results.isEmpty {
                    sidebarPlaceholder("No Matching Conversations")
                }
            } else {
                if !isCompact {
                    sidebarAction("New Chat", symbol: "square.and.pencil", action: startNewChat)
                        .disabled(cannotStartChat)
                }

                sidebarRow("Models", symbol: "square.stack.3d.up") {
                    coordinator.selectedSection = .models
                    isCompactDrawerPresented = false
                }

                if !lists.pinned.isEmpty {
                    Section(isExpanded: $isPinnedExpanded) {
                        ForEach(lists.pinned) { chatRow($0) }
                    } header: {
                        sidebarGroupHeader("Pinned")
                    }
                }

                Section(isExpanded: $areProjectsExpanded) {
                    ForEach(lists.projects) { project in
                        projectRow(project.name)
                        if expandedProjects.contains(project.name) {
                            projectNewChatRow(project.name)
                            ForEach(project.chats) { chatRow($0, isIndented: true) }
                        }
                    }
                    sidebarRow("New Project", symbol: "plus") { beginProject(.create) }
                } header: {
                    sidebarGroupHeader("Projects")
                }

                Section {
                    if lists.recents.isEmpty {
                        sidebarPlaceholder("No chats yet")
                    } else {
                        ForEach(lists.recents) { chatRow($0) }
                    }
                    sidebarRow("All History", symbol: "clock.arrow.circlepath") {
                        coordinator.selectedSection = .history
                        isCompactDrawerPresented = false
                    }
                } header: {
                    sidebarGroupHeader("Recents")
                }
            }
        }
        .listStyle(.sidebar)
        // Neutral icons; swipe actions keep the colors they set.
        .tint(Color.primary)

        // The iPhone drawer has its own search field and buttons at the bottom.
        return Group {
            if isCompact {
                // The drawer has its own title: no second top margin under it.
                list.contentMargins(.top, 0, for: .scrollContent)
            } else {
                list
                    .searchable(text: $sidebarSearch, placement: .sidebar, prompt: "Search")
                    .safeAreaInset(edge: .bottom, spacing: 0) { sidebarFooter }
            }
        }
    }

    private var cannotStartChat: Bool {
        chatViewModel.isLoadingModel || chatViewModel.isResettingConversation
    }

    private var rowPadding: CGFloat { isCompact ? 7 : 1 }

    private func sidebarPlaceholder(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .listRowSeparator(.hidden)
    }

    private func sidebarRow(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        sidebarAction(title, symbol: symbol, action: action)
            .padding(.vertical, rowPadding)
            .listRowSeparator(.hidden)
    }

    // MARK: - Projects

    var availableProjects: [String] {
        SidebarChatLists.projectNames(
            conversations: chatViewModel.recentConversations,
            createdProjects: createdProjects
        )
    }

    var createdProjects: [String] {
        createdProjectNames.split(separator: "\n").map(String.init)
    }

    private func projectRow(_ project: String) -> some View {
        let isExpanded = expandedProjects.contains(project)
        return Button {
            withAnimation(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.standard, reduceMotion: reduceMotion)) {
                if isExpanded {
                    expandedProjects.remove(project)
                } else {
                    expandedProjects.insert(project)
                }
            }
        } label: {
            HStack {
                Label(project, systemImage: "square.stack")
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, rowPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
        .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
        .contextMenu {
            Button("New Chat in Project", systemImage: "square.and.pencil") {
                startNewChat(inProject: project)
            }
            .disabled(cannotStartChat)
            Button("Project Settings", systemImage: "slider.horizontal.3") {
                beginProject(.edit(project))
            }
            Divider()
            Button("Delete Project", systemImage: "trash", role: .destructive) {
                projectToDelete = project
            }
        }
    }

    private func projectNewChatRow(_ project: String) -> some View {
        sidebarRow("New Chat", symbol: "square.and.pencil") {
            startNewChat(inProject: project)
        }
        .padding(.leading, 18)
        .disabled(cannotStartChat)
        .accessibilityLabel("New Chat in Project")
    }

    func beginProject(_ target: ProjectSheetTarget) {
        let name: String
        switch target {
        case .assign(let conversation): name = conversation.normalizedProjectName ?? ""
        case .create: name = ""
        case .edit(let project): name = project
        }
        projectDraft = name
        projectInstructionDraft = ProjectInstructionStore().instruction(for: name) ?? ""
        projectSetupDraft = ProjectSetupStore().setup(for: name)
        projectWorkspaces = nil
        projectSheet = target
    }

    func saveProject(_ name: String, instruction: String, setup: ProjectSetup, for target: ProjectSheetTarget) {
        projectSheet = nil
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if case .assign(let conversation) = target {
            Task {
                await chatViewModel.assignProject(trimmed, instruction: instruction, setup: setup, for: conversation)
            }
        } else if !trimmed.isEmpty {
            ProjectInstructionStore().setInstruction(instruction, for: trimmed)
            ProjectSetupStore().setSetup(setup, for: trimmed)
        }
        if !trimmed.isEmpty {
            // Kept by name, so that a project stays listed after its last chat leaves it.
            createdProjectNames = Set(createdProjects + [trimmed]).sorted().joined(separator: "\n")
            expandedProjects.insert(trimmed)
        }
    }

    /// The chats are kept: they only leave the project.
    func deleteProject(_ project: String) {
        createdProjectNames = createdProjects.filter { $0 != project }.joined(separator: "\n")
        expandedProjects.remove(project)
        ProjectInstructionStore().setInstruction("", for: project)
        ProjectSetupStore().setSetup(ProjectSetup(), for: project)
        let members = chatViewModel.recentConversations.filter { $0.normalizedProjectName == project }
        Task {
            for conversation in members {
                await chatViewModel.setProjectName(nil, for: conversation)
            }
        }
    }

    private func move(_ conversation: ConversationSummary, to project: String) {
        saveProject(
            project,
            instruction: ProjectInstructionStore().instruction(for: project) ?? "",
            setup: ProjectSetupStore().setup(for: project),
            for: .assign(conversation)
        )
    }

    // MARK: - Chats

    private func chatRow(
        _ conversation: ConversationSummary,
        isIndented: Bool = false,
        snippet: String? = nil
    ) -> some View {
        let isActive = conversation.id == chatViewModel.activeConversationID
        return Button {
            coordinator.openConversation(conversation)
            isCompactDrawerPresented = false
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(conversation.title)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if conversation.syncConflictOriginalID != nil {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                                .accessibilityLabel("Conflict copy")
                        }
                    }
                    if let snippet {
                        Text(snippet)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            } icon: {
                Image(systemName: conversation.pinned ? "pin" : "bubble.left")
            }
            .padding(.vertical, rowPadding)
            .padding(.leading, isIndented ? 18 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
        .listRowBackground(isActive ? LocalMLXTheme.accentWash : Color.clear)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .swipeActions(edge: .leading) {
            pinButton(conversation)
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
            pinButton(conversation)
            Menu("Move to Project", systemImage: "square.stack") {
                ForEach(availableProjects.filter { $0 != conversation.normalizedProjectName }, id: \.self) { project in
                    Button(project) { move(conversation, to: project) }
                }
                Button("New Project", systemImage: "plus") { beginProject(.assign(conversation)) }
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

    private func pinButton(_ conversation: ConversationSummary) -> some View {
        Button(conversation.pinned ? "Unpin" : "Pin", systemImage: conversation.pinned ? "pin.slash" : "pin") {
            Task { await chatViewModel.togglePin(for: conversation) }
        }
    }
}
