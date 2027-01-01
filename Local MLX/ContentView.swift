import CoreSpotlight
import SwiftUI

struct ContentView: View {
    @AppStorage(SpotlightIndexer.enabledKey) private var spotlightEnabled = false
    @AppStorage("localMLX.spotlightWasUsed") private var spotlightWasUsed = false
    @Bindable var coordinator: AppCoordinator

    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @AppStorage("localMLX.hasCompletedFirstLaunchPresentation") private var hasCompletedFirstLaunchPresentation = false
    @AppStorage(ICloudSyncPreferenceKeys.enabled) var isICloudSyncEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale

    @State var sidebarSearch = ""
    @State var expandedProjects: Set<String> = []
    @State var isPinnedExpanded = true
    @State var areProjectsExpanded = true
    @State var projectToDelete: String?
    /// Projects kept by name, one per line.
    @AppStorage("localMLX.createdProjects") var createdProjectNames = ""
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var isCompactDrawerPresented = false
    @State var conversationToRename: ConversationSummary?
    @State var renameDraft = ""
    @State var projectSheet: ProjectSheetTarget?
    @State var projectDraft = ""
    @State var projectInstructionDraft = ""
    @State var projectSetupDraft = ProjectSetup()
    @State var conversationToDelete: ConversationSummary?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var modelLibrary: LocalModelLibrary { coordinator.modelLibrary }
    private var conversationStore: LocalConversationStore { coordinator.conversationStore }
    private var generationSettings: GenerationSettingsStore { coordinator.generationSettings }
    var chatViewModel: LocalChatViewModel { coordinator.chatViewModel }
    private var localAPIServer: LocalAPIServer { coordinator.localAPIServer }
    private var speechInput: OnDeviceSpeechInput { coordinator.speechInput }

    var body: some View {
        Group {
            #if os(iOS)
            IOSRootView(
                coordinator: coordinator,
                isDrawerPresented: $isCompactDrawerPresented,
                search: $sidebarSearch,
                onNewChat: startNewChat,
                sidebarContent: { appSidebar },
                detailContent: { section in detailContent(for: section) }
            )
            #else
            MacOSRootView(
                coordinator: coordinator,
                sidebarContent: { appSidebar },
                detailContent: { section in
                    detailContent(for: section)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(detailBackground)
                }
            )
            #endif
        }
        .tint(LocalMLXTheme.accent)
        .environment(\.openMCPSettings, OpenMCPSettingsAction {
            coordinator.settingsCategory = .mcp
            coordinator.selectedSection = .settings
        })
        .environment(\.isSettingsAreaPresented, coordinator.selectedSection?.isSettingsArea ?? false)
        .sheet(isPresented: $coordinator.isFirstLaunchPresentationPresented) {
            OnboardingView(downloads: coordinator.modelCenter, library: modelLibrary) { outcome in
                hasCompletedFirstLaunchPresentation = true
                coordinator.finishOnboarding(outcome)
            }
        }
        .sheet(item: $conversationToRename) { conversation in
            NavigationStack {
                Form {
                    TextField("Conversation title", text: $renameDraft)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Conversation title")
                }
                .formStyle(.grouped)
                .localizedNavigationTitle("Rename Conversation")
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
        // The sheet changes the memory choice and forgets project facts: send both at once.
        .sheet(item: $projectSheet, onDismiss: { Task { await coordinator.sync.syncIfEnabled() } }) { target in
            ProjectAssignmentSheet(
                target: target,
                projects: availableProjects,
                skills: chatViewModel.installedSkills.filter(\.isEnabled),
                documentStore: chatViewModel.documentStore,
                memoryStore: chatViewModel.memoryStore,
                projectDraft: $projectDraft,
                instructionDraft: $projectInstructionDraft,
                setupDraft: $projectSetupDraft,
                onCancel: { projectSheet = nil },
                onSave: { name, instruction, setup in
                    saveProject(name, instruction: instruction, setup: setup, for: target)
                }
            )
            #if os(macOS)
            .frame(minWidth: 420, minHeight: 480)
            #endif
            .presentationDetents([.large])
        }
        .confirmationDialog(
            "Delete this project?",
            isPresented: Binding(
                get: { projectToDelete != nil },
                set: { if !$0 { projectToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Project", role: .destructive) {
                if let target = projectToDelete {
                    projectToDelete = nil
                    deleteProject(target)
                }
            }
            Button("Cancel", role: .cancel) {
                projectToDelete = nil
            }
        } message: {
            Text("Its chats are kept. The project's instruction, skills, workspace choice and memory are removed.")
        }
        .confirmationDialog(
            "Delete this conversation?",
            isPresented: Binding(
                get: { conversationToDelete != nil },
                set: { if !$0 { conversationToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = conversationToDelete {
                Button("Archive") {
                    conversationToDelete = nil
                    Task { await chatViewModel.setArchived(true, for: target) }
                }
            }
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
        .task {
            await presentFirstLaunchIfNeeded()
            coordinator.takeSharedText()
            await coordinator.startupSync()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                coordinator.takeSharedText()
                Task { await coordinator.sync.syncIfEnabled() }
            }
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
        .sheet(isPresented: $coordinator.isVoiceConversationPresented) {
            VoiceConversationView(
                io: .live(coordinator: coordinator, locale: locale),
                liveWords: { coordinator.speechInput.transcript },
                level: { coordinator.speechInput.level }
            )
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
        .onContinueUserActivity(CSSearchableItemActionType) { userActivity in
            coordinator.handleSpotlight(userActivity)
        }
        .task(id: SpotlightState(
            enabled: spotlightEnabled,
            titles: coordinator.chatViewModel.recentConversations.map { "\($0.id) \($0.title)" }
        )) {
            // Nothing to remove on a device where Spotlight was never turned on.
            guard spotlightEnabled || spotlightWasUsed else { return }
            spotlightWasUsed = spotlightEnabled
            await SpotlightIndexer.update(coordinator.chatViewModel.recentConversations, enabled: spotlightEnabled)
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

    /// A sheet presented while a Mac window is still laying itself out for the first time can raise
    /// an AppKit exception, so this waits for the window. Tests host the app and need no sheet.
    private func presentFirstLaunchIfNeeded() async {
        guard !hasCompletedFirstLaunchPresentation,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        else { return }
        try? await Task.sleep(for: .milliseconds(200))
        coordinator.isFirstLaunchPresentationPresented = true
    }

    private var activeHandoffConversation: HandoffConversationPayload? {
        guard coordinator.selectedSection == .chat,
              chatViewModel.hasMessages,
              !chatViewModel.isPrivateChat,
              // A locked app does not announce its chat titles to nearby devices.
              !UserDefaults.standard.bool(forKey: LocalMLXPreferenceKeys.appLockEnabled)
        else { return nil }
        return HandoffConversationPayload(
            id: chatViewModel.activeConversationID,
            title: chatViewModel.currentConversationTitle
        )
    }

    #if os(macOS)
    /// Settings pages sit on the grouped background, chat and workspaces on the canvas.
    private var detailBackground: Color {
        if case .category = currentSettingsDestination {
            LocalMLXTheme.groupedBackground
        } else {
            LocalMLXTheme.canvasBackground
        }
    }
    #endif

    @ViewBuilder
    private func detailContent(for section: AppSection?) -> some View {
        switch section {
        case .chat:
            ChatView(
                library: modelLibrary,
                viewModel: chatViewModel,
                generationSettings: generationSettings,
                composer: coordinator.composer,
                onVoiceInput: toggleDictation,
                isVoiceInputActive: speechInput.isActive,
                onVoiceConversation: { coordinator.isVoiceConversationPresented = true },
                workspaceHandoff: $coordinator.documentHandoff,
                pendingPromptDraft: $coordinator.pendingPromptDraft,
                isInspectorPresented: $coordinator.isInspectorPresented,
                externalFocusTrigger: coordinator.composerFocusRequestCount,
                onOpenDiscover: { coordinator.selectedSection = .discover },
                onOpenModels: { coordinator.selectedSection = .models },
                onOpenSkills: { coordinator.selectedSection = .skills },
                onOpenRuntimeSettings: { openSettings(.category(.performance)) },
                modelCenter: coordinator.modelCenter
            )
            .modifier(MainScreenChrome(section: $coordinator.selectedSection))
        case .discover:
            ModelCenterView(
                library: modelLibrary,
                isPresentedAsSheet: false,
                viewModel: coordinator.modelCenter,
                onSelectInstalledModel: { _ in
                    coordinator.selectedSection = .chat
                },
                deviceMemory: ModelDeviceMemory(
                    viewModel: chatViewModel,
                    settings: coordinator.generationSettings.settings,
                    onOpenRuntimeSettings: { openSettings(.category(.performance)) }
                )
            )
        case .compare:
            ModelComparisonView(
                library: modelLibrary,
                chatViewModel: chatViewModel,
                generationSettings: generationSettings,
                comparisonModel: coordinator.comparison,
                onOpenDiscover: { coordinator.selectedSection = .discover },
                onOpenChat: { coordinator.selectedSection = .chat }
            )
            .modifier(MainScreenChrome(section: $coordinator.selectedSection))
        case .documents:
            DocumentWorkspaceView { attachments, query in
                Task {
                    await coordinator.startNewConversation()
                    coordinator.documentHandoff = ChatWorkspaceHandoff(
                        attachments: attachments,
                        query: query,
                        // A busy chat could not be left: the question waits in its composer.
                        sends: chatViewModel.messages.isEmpty && !chatViewModel.isBusy
                    )
                }
            }
        case .voiceStudio:
            VoiceStudioView()
        case .skills:
            SkillsCenterView(chatViewModel: chatViewModel)
        case .history:
            ConversationHistoryView(store: conversationStore, coordinator: coordinator) { conversation in
                coordinator.openConversation(conversation)
            }
        case .models:
            ModelLibraryView(
                library: modelLibrary,
                modelCenter: coordinator.modelCenter,
                loadedModelID: chatViewModel.loadedModelID,
                isModelBusy: chatViewModel.isBusy,
                onUnloadSelectedModel: { await chatViewModel.unloadModel() },
                onOpenDiscover: { coordinator.selectedSection = .discover },
                deviceMemory: ModelDeviceMemory(
                    viewModel: chatViewModel,
                    settings: coordinator.generationSettings.settings,
                    onOpenRuntimeSettings: { openSettings(.category(.performance)) }
                )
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
        switch speechInput.state {
        case .listening:
            speechInput.stopListening()
            return
        case .finishing:
            // A second press gives up on a slow transcription.
            speechInput.cancelListening()
            return
        case .idle, .requestingAuthorization:
            break
        }

        ResponseSpeechCoordinator.shared.stop()
        let conversationID = chatViewModel.activeConversationID
        var dictation = DictationDraft(draft.wrappedValue)
        Task { @MainActor in
            do {
                try await speechInput.startListening { words, _ in
                    // Words dictated for one chat never land in another.
                    guard chatViewModel.activeConversationID == conversationID else { return }
                    draft.wrappedValue = dictation.merging(words, into: draft.wrappedValue)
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

private struct SpotlightState: Equatable {
    let enabled: Bool
    let titles: [String]
}
