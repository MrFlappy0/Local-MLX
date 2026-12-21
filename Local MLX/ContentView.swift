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
                isCompactHistoryPresented: $isCompactDrawerPresented,
                onOpenHistory: { coordinator.selectedSection = .history },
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
            NavigationStack {
                Form {
                    TextField("Project name", text: $projectDraft)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Project name")
                    if !availableProjects.isEmpty {
                        Section("Existing Projects") {
                            ForEach(availableProjects, id: \.self) { project in
                                Button(project) {
                                    projectDraft = project
                                    projectInstructionDraft = ProjectInstructionStore().instruction(for: project) ?? ""
                                }
                            }
                        }
                    }
                    Section {
                        TextField("Project instruction", text: $projectInstructionDraft, axis: .vertical)
                            .lineLimit(3...8)
                            .accessibilityLabel("Project instruction")
                    } header: {
                        Text("Project Instruction")
                    } footer: {
                        Text("Applied to chats in this project that have no instruction of their own.")
                    }
                }
                .formStyle(.grouped)
                .navigationTitle("Assign Project")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { conversationForProject = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let target = conversation
                            let nextProject = projectDraft
                            let nextInstruction = projectInstructionDraft
                            conversationForProject = nil
                            Task { await chatViewModel.assignProject(nextProject, instruction: nextInstruction, for: target) }
                        }
                    }
                }
            }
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

    private var appSidebar: some View {
        List(selection: $coordinator.selectedSection) {
            Section {
                HStack(spacing: 8) {
                    Button {
                        isCompactDrawerPresented = false
                        Task { await coordinator.startNewConversation() }
                    } label: {
                        Label("New Chat", systemImage: "square.and.pencil")
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .layoutPriority(1)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .disabled(chatViewModel.isLoadingModel || chatViewModel.isResettingConversation)

                    Button {
                        isCompactDrawerPresented = false
                        coordinator.isCommandPalettePresented = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .help("Command Palette (⌘K)")
                    .accessibilityLabel("Command Palette")
                }
            }

            if !pinnedConversations.isEmpty {
                Section("Pinned") {
                    ForEach(pinnedConversations) { conversation in
                        sidebarConversationRow(conversation)
                    }
                }
            }

            Section {
                if !availableProjects.isEmpty {
                    Picker("Project", selection: $selectedProjectFilter) {
                        Text("All Projects").tag(Optional<String>.none)
                        ForEach(availableProjects, id: \.self) { project in
                            Text(project).tag(Optional(project))
                        }
                    }
                    .pickerStyle(.menu)
                    .font(.caption)
                }

                if unpinnedConversations.isEmpty && pinnedConversations.isEmpty {
                    Text(sidebarSearch.isEmpty ? "No recent conversations" : "No Matching Conversations")
                        .font(.caption)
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
                }

                sidebarLink("All History", symbol: "clock.arrow.circlepath", section: .history)
            } header: {
                sidebarGroupHeader("Recent Chats")
            }

            #if os(macOS)
            workspaceSidebarSection
            #else
            if horizontalSizeClass != .compact {
                workspaceSidebarSection
            }
            #endif
        }
        .listStyle(.sidebar)
        .listItemTint(.monochrome)
        #if os(macOS)
        .searchable(text: $sidebarSearch, placement: .sidebar, prompt: "Search")
        #else
        .searchable(
            text: $sidebarSearch,
            placement: horizontalSizeClass == .compact ? .navigationBarDrawer(displayMode: .always) : .sidebar,
            prompt: "Search"
        )
        #endif
        .onChange(of: coordinator.selectedSection) { _, _ in
            isCompactDrawerPresented = false
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            sidebarModelStatus
        }
        .navigationSplitViewColumnWidth(min: 224, ideal: 252)
    }

    @ViewBuilder
    private var workspaceSidebarSection: some View {
        Section {
            sidebarLink("Chat", symbol: "bubble.left.and.bubble.right", section: .chat)
            sidebarLink("Models", symbol: "square.stack.3d.up", section: .models)
            sidebarLink("Discover", symbol: "globe", section: .discover)
            sidebarLink("Documents", symbol: "doc.text.magnifyingglass", section: .documents)
            sidebarLink("Skills", symbol: "sparkles.rectangle.stack", section: .skills)
            sidebarLink("Compare", symbol: "rectangle.split.2x1", section: .compare)
            sidebarLink("Settings", symbol: "gearshape", section: .settings)
        } header: {
            sidebarGroupHeader("Workspace")
        }
    }

    /// One header style for every sidebar group, so "Recent Chats", the date buckets and "Workspace" read as one system.
    private func sidebarGroupHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func sidebarLink(_ title: LocalizedStringKey, symbol: String, section: AppSection) -> some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            Button {
                coordinator.selectedSection = section
                isCompactDrawerPresented = false
            } label: {
                HStack {
                    Label(title, systemImage: symbol)
                    Spacer()
                    if coordinator.selectedSection == section {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(coordinator.selectedSection == section ? Color.accentColor : Color.primary)
        } else {
            Label(title, systemImage: symbol)
                .tag(section)
        }
        #else
        Label(title, systemImage: symbol)
            .tag(section)
        #endif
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
                projectDraft = conversation.normalizedProjectName ?? ""
                projectInstructionDraft = conversation.normalizedProjectName.flatMap { ProjectInstructionStore().instruction(for: $0) } ?? ""
                conversationForProject = conversation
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

    private var sidebarModelStatus: some View {
        SidebarModelStatusFooter(
            selectedModel: modelLibrary.selectedModel,
            chatViewModel: chatViewModel,
            onSelectDestination: { destination in
                coordinator.selectedSection = destination
                isCompactDrawerPresented = false
            },
            onShowFirstLaunch: {
                coordinator.isFirstLaunchPresentationPresented = true
                isCompactDrawerPresented = false
            }
        )
    }
}

private struct SidebarModelStatusFooter: View {
    let selectedModel: LocalModel?
    let chatViewModel: LocalChatViewModel
    let onSelectDestination: (AppSection) -> Void
    let onShowFirstLaunch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()

            HStack(spacing: 8) {
                if let model = selectedModel {
                    Button {
                        onSelectDestination(.models)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(sidebarStatusColor(for: model))
                                    .frame(width: 7, height: 7)
                                    .accessibilityHidden(true)

                                Text(sidebarStatusTitle(for: model))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)

                                Spacer(minLength: 4)

                                if let snapshot = chatViewModel.gpuMemorySnapshot,
                                   chatViewModel.loadedModelID == model.id {
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(snapshot.activeBytes), countStyle: .memory))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                            }

                            Text(model.name)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.primary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Manage installed models")
                    .accessibilityElement(children: .combine)
                } else {
                    Button {
                        onSelectDestination(.discover)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "cpu")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(LocalMLXTheme.accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("No model selected")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("Browse Hugging Face")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Menu {
                    Button("Show the introduction", systemImage: "questionmark.circle") {
                        onShowFirstLaunch()
                    }
                    Button("Settings", systemImage: "gearshape") {
                        onSelectDestination(.settings)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .accessibilityLabel("Help and Settings")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func sidebarStatusTitle(for model: LocalModel) -> LocalizedStringKey {
        if chatViewModel.isLoadingModel { return "Loading…" }
        if chatViewModel.isGenerating { return chatViewModel.isThinking ? "Thinking…" : "Generating…" }
        if chatViewModel.loadedModelID == model.id { return "Ready" }
        if chatViewModel.modelLoadError != nil { return "Load Error" }
        return "Unloaded"
    }

    private func sidebarStatusColor(for model: LocalModel) -> Color {
        if chatViewModel.isLoadingModel { return .orange }
        if chatViewModel.isGenerating { return LocalMLXTheme.accent }
        if chatViewModel.loadedModelID == model.id { return .green }
        if chatViewModel.modelLoadError != nil { return .orange }
        return .secondary.opacity(0.6)
    }
}
