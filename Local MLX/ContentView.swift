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

    var body: some View {
        Group {
            #if os(iOS)
            if horizontalSizeClass == .compact {
                compactIOSNavigation
            } else {
                splitNavigation
            }
            #else
            splitNavigation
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
            .frame(minWidth: 680, minHeight: 620)
            #endif
        }
        .sheet(item: $conversationToRename) { conversation in
            NavigationStack {
                Form {
                    TextField("Conversation title", text: $renameDraft)
                        .textFieldStyle(.roundedBorder)
                }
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
                    if !availableProjects.isEmpty {
                        Section("Existing Projects") {
                            ForEach(availableProjects, id: \.self) { project in
                                Button(project) {
                                    projectDraft = project
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Assign Project")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { conversationForProject = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let target = conversation
                            let nextProject = projectDraft
                            conversationForProject = nil
                            Task { await chatViewModel.setProjectName(nextProject, for: target) }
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
              !chatViewModel.messages.isEmpty
        else { return nil }
        return HandoffConversationPayload(
            id: chatViewModel.activeConversationID,
            title: chatViewModel.currentConversationTitle
        )
    }

    private var splitNavigation: some View {
        NavigationSplitView {
            appSidebar
        } detail: {
            detailContent
        }
        .navigationSplitViewStyle(.balanced)
    }

    #if os(iOS)
    private var compactIOSNavigation: some View {
        NavigationStack {
            detailContent
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            isCompactDrawerPresented = true
                        } label: {
                            Label("Conversations and Menu", systemImage: "sidebar.left")
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            coordinator.isCommandPalettePresented = true
                        } label: {
                            Label("Command Palette", systemImage: "magnifyingglass")
                        }
                    }
                }
        }
        .sheet(isPresented: $isCompactDrawerPresented) {
            NavigationStack {
                appSidebar
                    .navigationTitle("Local MLX")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isCompactDrawerPresented = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }
    #endif

    private var appSidebar: some View {
        VStack(spacing: 0) {
            List(selection: $coordinator.selectedSection) {
                Section {
                    Button {
                        isCompactDrawerPresented = false
                        Task { await coordinator.startNewConversation() }
                    } label: {
                        Label("New Conversation", systemImage: "square.and.pencil")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .disabled(chatViewModel.isLoadingModel || chatViewModel.isResettingConversation)
                }

                Section("Workspace") {
                    sidebarLink("Chat", symbol: "bubble.left.and.bubble.right", section: .chat)
                    sidebarLink("Discover", symbol: "globe", section: .discover)
                    sidebarLink("Compare", symbol: "rectangle.split.2x1", section: .compare)
                    sidebarLink("Models", symbol: "square.stack.3d.up", section: .models)
                    sidebarLink("Documents", symbol: "doc.text.magnifyingglass", section: .documents)
                    sidebarLink("Settings", symbol: "gearshape", section: .settings)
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
                        ForEach(unpinnedConversations) { conversation in
                            sidebarConversationRow(conversation)
                        }
                    }

                    sidebarLink("All History", symbol: "clock.arrow.circlepath", section: .history)
                } header: {
                    HStack {
                        Text("Recent Chats")
                        Spacer()
                        Button {
                            coordinator.isFirstLaunchPresentationPresented = true
                            isCompactDrawerPresented = false
                        } label: {
                            Image(systemName: "questionmark.circle")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Show the introduction")
                        .accessibilityLabel("Show the introduction")
                    }
                }
            }
            .listStyle(.sidebar)
            .searchable(text: $sidebarSearch, placement: .sidebar, prompt: "Search")
            .onChange(of: coordinator.selectedSection) { _, _ in
                isCompactDrawerPresented = false
            }

            sidebarModelStatus
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .navigationSplitViewColumnWidth(min: 240, ideal: 264, max: 320)
    }

    private func sidebarLink(_ title: LocalizedStringKey, symbol: String, section: AppSection) -> some View {
        Label(title, systemImage: symbol)
            .tag(section)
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
                    Text(conversation.title)
                        .font(.subheadline)
                        .lineLimit(1)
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
            Button(
                conversation.pinned ? "Unpin" : "Pin",
                systemImage: conversation.pinned ? "pin.slash" : "pin"
            ) {
                Task { await chatViewModel.togglePin(for: conversation) }
            }
            Button("Assign Project", systemImage: "folder") {
                projectDraft = conversation.normalizedProjectName ?? ""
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
    private var detailContent: some View {
        switch coordinator.selectedSection {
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
                onOpenDiscover: { coordinator.selectedSection = .discover },
                onOpenModels: { coordinator.selectedSection = .models }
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
        case .history:
            ConversationHistoryView(store: conversationStore) { conversation in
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
        VStack(alignment: .leading, spacing: 8) {
            if let model = modelLibrary.selectedModel {
                HStack {
                    if chatViewModel.isLoadingModel {
                        Label("Loading Model", systemImage: "hourglass")
                    } else if chatViewModel.loadedModelID == model.id {
                        Label("On Device", systemImage: "lock.shield")
                    } else {
                        Label("Models", systemImage: "cpu")
                    }
                    Spacer(minLength: 4)
                    Circle()
                        .fill(
                            chatViewModel.isLoadingModel
                                ? Color.orange
                                : chatViewModel.loadedModelID == model.id
                                    ? LocalMLXTheme.accent
                                    : Color.secondary
                        )
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

                Text(model.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityLabel(model.name)

                if let snapshot = chatViewModel.gpuMemorySnapshot,
                   let ratio = snapshot.utilizationRatio,
                   chatViewModel.loadedModelID == model.id {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: ratio)
                            .progressViewStyle(.linear)
                            .tint(LocalMLXTheme.accent)
                        HStack {
                            Text("GPU")
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: Int64(snapshot.activeBytes), countStyle: .memory))
                                .monospacedDigit()
                        }
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    }
                }
            } else {
                Button {
                    coordinator.selectedSection = .discover
                    isCompactDrawerPresented = false
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "cpu")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LocalMLXTheme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("No model selected")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("Browse Hugging Face")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
    }
}
