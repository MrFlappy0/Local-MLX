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
                ForEach(results) { chatRow($0, snippet: hits.snippets[$0.id], showsPin: $0.pinned) }
                if isSearching {
                    sidebarPlaceholder("Searching…")
                } else if results.isEmpty {
                    sidebarPlaceholder("No Matching Conversations")
                }
            } else {
                destinationRows
                pinnedRows(lists.pinned)
                projectRows(lists.projects)
                recentRows(lists.recents)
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
                    .safeAreaBar(edge: .bottom, spacing: 0) { sidebarFooter }
            }
        }
    }

    private var cannotStartChat: Bool {
        chatViewModel.isLoadingModel || chatViewModel.isResettingConversation
    }

    private func sidebarPlaceholder(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .padding(.horizontal, LocalMLXTheme.Metrics.rowPadding)
            .sidebarListRow(isCompact: isCompact)
    }

    private func sidebarRow(
        _ title: LocalizedStringKey,
        symbol: String,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(title, systemImage: symbol, action: action)
            .buttonStyle(.gaugeRow(isSelected: isSelected))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func header(
        _ title: LocalizedStringKey,
        isExpanded: Binding<Bool>? = nil,
        addTitle: LocalizedStringKey? = nil,
        onAdd: (() -> Void)? = nil
    ) -> some View {
        SidebarSectionHeader(title: title, isExpanded: isExpanded, addTitle: addTitle, onAdd: onAdd)
            .sidebarListRow(isCompact: isCompact)
    }

    private func show(_ section: AppSection) {
        coordinator.selectedSection = section
        isCompactDrawerPresented = false
    }

    // MARK: - Sections

    @ViewBuilder
    private var destinationRows: some View {
        if !isCompact {
            sidebarRow("New Chat", symbol: "square.and.pencil", action: startNewChat)
                .disabled(cannotStartChat)
                .sidebarListRow()
        }
        sidebarRow("Models", symbol: "square.stack.3d.up", isSelected: coordinator.selectedSection == .models) {
            show(.models)
        }
        .sidebarListRow(isCompact: isCompact)
        VoiceStudioSidebarRow(
            isRecording: MeetingRecorder.shared.isActive,
            isSelected: coordinator.selectedSection == .voiceStudio
        ) {
            show(.voiceStudio)
        }
        .sidebarListRow(isCompact: isCompact)
        sidebarRow("History", symbol: "clock.arrow.circlepath", isSelected: coordinator.selectedSection == .history) {
            show(.history)
        }
        .sidebarListRow(isCompact: isCompact)
    }

    @ViewBuilder
    private func pinnedRows(_ pinned: [ConversationSummary]) -> some View {
        if !pinned.isEmpty {
            header("Pinned", isExpanded: $isPinnedExpanded)
            if isPinnedExpanded {
                ForEach(pinned) { chatRow($0) }
            }
        }
    }

    @ViewBuilder
    private func projectRows(_ projects: [SidebarChatLists.Project]) -> some View {
        header(
            "Projects",
            isExpanded: $areProjectsExpanded,
            addTitle: projects.isEmpty ? nil : "New Project",
            onAdd: projects.isEmpty ? nil : { beginProject(.create) }
        )
        if areProjectsExpanded {
            ForEach(projects) { project in
                projectRow(project.name)
                if expandedProjects.contains(project.name) {
                    projectNewChatRow(project.name)
                    ForEach(project.chats) { chatRow($0, isIndented: true) }
                }
            }
            // Without a project, the section would be empty.
            if projects.isEmpty {
                sidebarRow("New Project", symbol: "plus") { beginProject(.create) }
                    .sidebarListRow(isCompact: isCompact)
            }
        }
    }

    @ViewBuilder
    private func recentRows(_ recents: [ConversationSummary]) -> some View {
        if recents.isEmpty {
            header("Recents")
            sidebarPlaceholder("No chats yet")
        } else {
            ForEach(ConversationDateGroup.sections(for: recents)) { section in
                header(section.group.title)
                ForEach(section.conversations) { chatRow($0) }
            }
        }
        // Older chats than the listed ones are in the history.
        if recents.count == SidebarChatLists.recentLimit {
            sidebarRow("All History", symbol: "clock.arrow.circlepath") { show(.history) }
                .sidebarListRow(isCompact: isCompact)
        }
    }

    // MARK: - Projects

    private func projectRow(_ project: String) -> some View {
        let isExpanded = expandedProjects.contains(project)
        return SidebarProjectRow(name: project, isExpanded: isExpanded) {
            withAnimation(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.standard, reduceMotion: reduceMotion)) {
                if isExpanded {
                    expandedProjects.remove(project)
                } else {
                    expandedProjects.insert(project)
                }
            }
        } menu: {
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
        .sidebarListRow(isCompact: isCompact)
    }

    private func projectNewChatRow(_ project: String) -> some View {
        sidebarRow("New Chat", symbol: "square.and.pencil") {
            startNewChat(inProject: project)
        }
        .padding(.leading, 20)
        .disabled(cannotStartChat)
        .accessibilityLabel("New Chat in Project")
        .sidebarListRow(isCompact: isCompact)
    }

    // MARK: - Chats

    private func chatRow(
        _ conversation: ConversationSummary,
        isIndented: Bool = false,
        snippet: String? = nil,
        showsPin: Bool = false
    ) -> some View {
        let isActive = conversation.id == chatViewModel.activeConversationID
        let isChatShown = coordinator.selectedSection == .chat || coordinator.selectedSection == nil
        return SidebarChatRow(
            conversation: conversation,
            snippet: snippet,
            showsPin: showsPin,
            isSelected: isActive && isChatShown,
            isGenerating: isActive && chatViewModel.isGenerating,
            isIndented: isIndented,
            onOpen: {
                coordinator.openConversation(conversation)
                isCompactDrawerPresented = false
            },
            menu: { chatMenu(conversation) }
        )
        .sidebarListRow(isCompact: isCompact)
        .swipeActions(edge: .leading) {
            pinButton(conversation)
                .tint(LocalMLXTheme.warningFill)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                conversationToDelete = conversation
            }
            archiveButton(conversation)
        }
    }

    private func archiveButton(_ conversation: ConversationSummary) -> some View {
        Button("Archive", systemImage: "archivebox") {
            Task { await chatViewModel.setArchived(true, for: conversation) }
        }
    }

    @ViewBuilder
    private func chatMenu(_ conversation: ConversationSummary) -> some View {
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
        archiveButton(conversation)
        Button("Delete", systemImage: "trash", role: .destructive) {
            conversationToDelete = conversation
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

    private func pinButton(_ conversation: ConversationSummary) -> some View {
        Button(conversation.pinned ? "Unpin" : "Pin", systemImage: conversation.pinned ? "pin.slash" : "pin") {
            Task { await chatViewModel.togglePin(for: conversation) }
        }
    }
}
