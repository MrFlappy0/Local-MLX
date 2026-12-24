import SwiftUI

struct ContentView: View {
    @Bindable var coordinator: AppCoordinator

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("localMLX.hasCompletedFirstLaunchPresentation") private var hasCompletedFirstLaunchPresentation = false

    @State private var sidebarSearch = ""
    @State private var selectedProjectFilter: String?
    @State private var isCompactDrawerPresented = false
    @State private var conversationToRename: LocalConversation?
    @State private var renameDraft = ""
    @State private var conversationForProject: LocalConversation?
    @State private var projectDraft = ""
    @State private var projectInstructionDraft = ""
    @State private var conversationToDelete: LocalConversation?

    init(coordinator: AppCoordinator? = nil) {
        self.coordinator = coordinator ?? AppCoordinator()
    }

    private var modelLibrary: LocalModelLibrary { coordinator.modelLibrary }
    private var conversationStore: LocalConversationStore { coordinator.conversationStore }
    private var generationSettings: GenerationSettingsStore { coordinator.generationSettings }
    private var chatViewModel: LocalChatViewModel { coordinator.chatViewModel }
    private var localAPIServer: LocalAPIServer { coordinator.localAPIServer }
    private var speechInput: OnDeviceSpeechInput { coordinator.speechInput }

    private var availableProjects: [String] {
        Array(Set(chatViewModel.recentConversations.compactMap(\.normalizedProjectName))).sorted()
    }

    private var filteredRecentConversations: [LocalConversation] {
        let query = sidebarSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        var source = chatViewModel.recentConversations
        if let selectedProjectFilter {
            source = source.filter { $0.normalizedProjectName == selectedProjectFilter }
        }
        guard !query.isEmpty else { return Array(source.prefix(20)) }
        return source.filter {
            $0.title.localizedStandardContains(query)
                || $0.preview.localizedStandardContains(query)
                || ($0.normalizedProjectName?.localizedStandardContains(query) ?? false)
        }
    }

    private var pinnedConversations: [LocalConversation] {
        filteredRecentConversations.filter(\.pinned)
    }

    private var unpinnedConversations: [LocalConversation] {
        filteredRecentConversations.filter { !$0.pinned }
    }

    /// Sidebar buckets for recent chats, newest first, in the order ChatGPT and Claude use.
    private enum RecentDateGroup: Int, CaseIterable, Identifiable {
        case today, yesterday, previousWeek, older

        var id: Int { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .today: "Today"
            case .yesterday: "Yesterday"
            case .previousWeek: "Previous 7 Days"
            case .older: "Older"
            }
        }
    }

    private struct RecentConversationGroup: Identifiable {
        let group: RecentDateGroup
        let conversations: [LocalConversation]
        var id: RecentDateGroup { group }
    }

    private var recentConversationGroups: [RecentConversationGroup] {
        let calendar = Calendar.current
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: .now) ?? .distantPast
        var buckets: [RecentDateGroup: [LocalConversation]] = [:]
        for conversation in unpinnedConversations.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let group: RecentDateGroup
            if calendar.isDateInToday(conversation.updatedAt) {
                group = .today
            } else if calendar.isDateInYesterday(conversation.updatedAt) {
                group = .yesterday
            } else if conversation.updatedAt >= weekAgo {
                group = .previousWeek
            } else {
                group = .older
            }
            buckets[group, default: []].append(conversation)
        }
        return RecentDateGroup.allCases.compactMap { group in
            guard let items = buckets[group], !items.isEmpty else { return nil }
            return RecentConversationGroup(group: group, conversations: items)
        }
    }

    var body: some View {
        Group {
            #if os(iOS)
            IOSRootView(
                coordinator: coordinator,
                isDrawerPresented: $isCompactDrawerPresented,
                onNewChat: startNewChat,
                sidebarContent: { appSidebar },
                detailContent: { section in detailContent(for: section) }
            )
            #else
            MacOSRootView(
                coordinator: coordinator,
                sidebarContent: { appSidebar },
                detailContent: { section in detailContent(for: section) }
            )
            #endif
        }
        .tint(LocalMLXTheme.accent)
        .sheet(isPresented: $coordinator.isFirstLaunchPresentationPresented) {
            FirstLaunchPresentationView(
                onChooseModel: {
                    hasCompletedFirstLaunchPresentation = true
                    coordinator.selectedSection = .discover
                    coordinator.isFirstLaunchPresentationPresented = false
                },
                onContinue: {
                    hasCompletedFirstLaunchPresentation = true
                    coordinator.isFirstLaunchPresentationPresented = false
                }
            )
            #if os(macOS)
            .frame(minWidth: 680, minHeight: 600)
            #endif
        }
        .sheet(item: $conversationToRename) { conversation in
            NavigationStack {
                Form {
                    TextField("Conversation title", text: $renameDraft)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Conversation title")
                }
                .formStyle(.grouped)
                .navigationTitle("Rename Conversation")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { conversationToRename = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let target = conversation
                            let nextTitle = renameDraft
                            conversationToRename = nil
                            Task { await chatViewModel.renameConversation(target, to: nextTitle) }
                        }
                        .disabled(renameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 340, minHeight: 160)
            #endif
            .presentationDetents([.height(220)])
        }
        .sheet(item: $conversationForProject) { conversation in
            ProjectAssignmentSheet(
                projects: availableProjects,
                projectDraft: $projectDraft,
                instructionDraft: $projectInstructionDraft,
                onCancel: { conversationForProject = nil },
                onSave: { nextProject, nextInstruction in
                    conversationForProject = nil
                    Task { await chatViewModel.assignProject(nextProject, instruction: nextInstruction, for: conversation) }
                }
            )
            #if os(macOS)
            .frame(minWidth: 340, minHeight: 200)
            #endif
            .presentationDetents([.medium])
        }
        .confirmationDialog(
            "Delete this conversation?",
            isPresented: Binding(
                get: { conversationToDelete != nil },
                set: { if !$0 { conversationToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = conversationToDelete {
                    conversationToDelete = nil
                    Task { await chatViewModel.deleteConversation(target) }
                }
            }
            Button("Cancel", role: .cancel) {
                conversationToDelete = nil
            }
        }
        .onAppear {
            guard !hasCompletedFirstLaunchPresentation else { return }
            coordinator.isFirstLaunchPresentationPresented = true
        }
        .task {
            await coordinator.startupSync()
        }
        .onChange(of: coordinator.selectedSection) { _, section in
            if section != .chat, speechInput.isListening {
                speechInput.cancelListening()
            }
        }
        .onOpenURL { url in
            coordinator.handleDeepLink(url)
        }
        .sheet(isPresented: $coordinator.isCommandPalettePresented) {
            CommandPaletteView(coordinator: coordinator)
                .onAppear { isCompactDrawerPresented = false }
        }
        .sheet(isPresented: $coordinator.isShortcutsHelpPresented) {
            KeyboardShortcutsView()
        }
        .userActivity(LocalMLXHandoff.conversationActivityType, element: activeHandoffConversation) { payload, activity in
            activity.title = payload.title
            activity.isEligibleForHandoff = true
            activity.isEligibleForSearch = false
            activity.isEligibleForPublicIndexing = false
            activity.requiredUserInfoKeys = [LocalMLXHandoff.conversationIDKey]
            activity.userInfo = [
                LocalMLXHandoff.conversationIDKey: payload.id.uuidString,
                LocalMLXHandoff.conversationTitleKey: payload.title,
            ]
        }
        .onContinueUserActivity(LocalMLXHandoff.conversationActivityType) { userActivity in
            coordinator.handleUserActivity(userActivity)
        }
        #if os(iOS)
        .background {
            Button("Command Palette") {
                coordinator.isCommandPalettePresented.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
            .hidden()
        }
        #endif
    }

    private var activeHandoffConversation: HandoffConversationPayload? {
        guard coordinator.selectedSection == .chat,
              chatViewModel.hasMessages
        else { return nil }
        return HandoffConversationPayload(
            id: chatViewModel.activeConversationID,
            title: chatViewModel.currentConversationTitle
        )
    }

    private var isSettingsArea: Bool {
        coordinator.selectedSection?.isSettingsArea ?? false
    }

    private var appSidebar: some View {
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
        List {
            if !isCompact {
                Section {
                    if availableProjects.isEmpty {
                        Text("No projects yet")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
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
                    ForEach(recentConversationGroups) { section in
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
            Label(destination.title, systemImage: destination.symbol)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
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
        return Button {
            selectedProjectFilter = isSelected ? nil : project
        } label: {
            Label(project, systemImage: isSelected ? "folder.fill" : "folder")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? LocalMLXTheme.accentWash : Color.clear)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var activeSavedConversation: LocalConversation? {
        chatViewModel.recentConversations.first { $0.id == chatViewModel.activeConversationID }
    }

    private func beginProjectAssignment(_ conversation: LocalConversation) {
        projectDraft = conversation.normalizedProjectName ?? ""
        projectInstructionDraft = conversation.normalizedProjectName.flatMap { ProjectInstructionStore().instruction(for: $0) } ?? ""
        conversationForProject = conversation
    }

    private func startNewChat() {
        isCompactDrawerPresented = false
        Task { await coordinator.startNewConversation() }
    }

    /// One header style for every sidebar group.
    private func sidebarGroupHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }

    private func sidebarConversationRow(_ conversation: LocalConversation) -> some View {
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

    @ViewBuilder
    private func detailContent(for section: AppSection?) -> some View {
        switch section {
        case .chat:
            ChatView(
                library: modelLibrary,
                viewModel: chatViewModel,
                generationSettings: generationSettings,
                onVoiceInput: toggleDictation,
                isVoiceInputActive: speechInput.isListening,
                workspaceHandoff: $coordinator.documentHandoff,
                pendingPromptDraft: $coordinator.pendingPromptDraft,
                isInspectorPresented: $coordinator.isInspectorPresented,
                externalFocusTrigger: coordinator.composerFocusRequestCount,
                onOpenDiscover: { coordinator.selectedSection = .discover },
                onOpenModels: { coordinator.selectedSection = .models },
                onOpenSkills: { coordinator.selectedSection = .skills }
            )
            .modifier(MainScreenChrome(section: $coordinator.selectedSection))
        case .discover:
            ModelCenterView(
                library: modelLibrary,
                isPresentedAsSheet: false,
                onSelectInstalledModel: { _ in
                    coordinator.selectedSection = .chat
                }
            )
        case .compare:
            ModelComparisonView(
                library: modelLibrary,
                chatViewModel: chatViewModel,
                generationSettings: generationSettings,
                onOpenDiscover: { coordinator.selectedSection = .discover }
            )
            .modifier(MainScreenChrome(section: $coordinator.selectedSection))
        case .documents:
            DocumentWorkspaceView { attachments, query in
                coordinator.documentHandoff = ChatWorkspaceHandoff(attachments: attachments, query: query)
                coordinator.selectedSection = .chat
            }
        case .skills:
            SkillsCenterView(chatViewModel: chatViewModel)
        case .history:
            ConversationHistoryView(store: conversationStore, coordinator: coordinator) { conversation in
                coordinator.openConversation(conversation)
            }
        case .models:
            ModelLibraryView(
                library: modelLibrary,
                loadedModelID: chatViewModel.loadedModelID,
                isModelBusy: chatViewModel.isBusy,
                onUnloadSelectedModel: { await chatViewModel.unloadModel() },
                onOpenDiscover: { coordinator.selectedSection = .discover }
            )
        case .settings:
            AppSettingsView(
                coordinator: coordinator,
                externalCategory: coordinator.settingsCategory,
                onOpenModels: { coordinator.selectedSection = .models },
                onOpenHistory: { coordinator.selectedSection = .history },
                onOpenGeneration: { coordinator.selectedSection = .settingsGeneration },
                onOpenLocalAPI: { coordinator.selectedSection = .settingsLocalAPI }
            )
        case .settingsGeneration:
            GenerationSettingsView(store: generationSettings)
        case .settingsLocalAPI:
            LocalAPIServerSettingsView(server: localAPIServer)
        case nil:
            ContentUnavailableView {
                Label("Choose a Destination", systemImage: "sidebar.left")
            } description: {
                Text("Choose a section from the sidebar to continue.")
            }
        }
    }

    private func toggleDictation(in draft: Binding<String>) {
        if speechInput.isListening {
            speechInput.stopListening()
            return
        }

        Task { @MainActor in
            do {
                try await speechInput.startListening(
                    existingText: draft.wrappedValue
                ) { updatedDraft, _ in
                    draft.wrappedValue = updatedDraft
                }
            } catch {
                chatViewModel.reportError(error.localizedDescription)
            }
        }
    }
}

/// The Chat | Compare switch at the top of both main screens.
private struct MainScreenChrome: ViewModifier {
    @Binding var section: AppSection?

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ModeSwitcher(section: $section)
                }
            }
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
