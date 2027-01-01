import SwiftUI

/// The sidebar shell, the settings list and the project actions; the chat history is in
/// `ContentView+ChatSidebar`.
extension ContentView {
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

    var isCompact: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var settingsSidebar: some View {
        List {
            Button("Chat", systemImage: "arrow.left") {
                coordinator.selectedSection = .chat
            }
            .buttonStyle(.gaugeRow())
            .help("Back to the chat")
            .sidebarListRow()

            ForEach(SettingsGroup.all) { group in
                SidebarSectionHeader(title: group.title)
                    .sidebarListRow()
                ForEach(group.destinations) { settingsRow($0) }
            }
        }
        .listStyle(.sidebar)
    }

    var sidebarFooter: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(LocalMLXTheme.hairline)
                .frame(height: 1)

            VStack(spacing: LocalMLXTheme.Spacing.xs) {
                DeviceMemoryFooter(
                    viewModel: chatViewModel,
                    settings: coordinator.generationSettings.settings,
                    onOpenRuntimeSettings: { openSettings(.category(.performance)) }
                )

                HStack(spacing: LocalMLXTheme.Spacing.xs) {
                    Button("Settings", systemImage: "gearshape") {
                        coordinator.settingsCategory = .general
                        coordinator.selectedSection = .settings
                    }
                    .buttonStyle(.gaugeRow())

                    if isICloudSyncEnabled {
                        SyncStatusButton(coordinator: coordinator)
                    }
                }
            }
            .padding(LocalMLXTheme.Spacing.sm)
        }
    }

    var currentSettingsDestination: SettingsDestination? {
        SettingsDestination.current(section: coordinator.selectedSection, category: coordinator.settingsCategory)
    }

    func openSettings(_ destination: SettingsDestination) {
        switch destination {
        case .category(let category):
            coordinator.settingsCategory = category
            coordinator.selectedSection = .settings
        case .section(let section):
            coordinator.selectedSection = section
        }
    }

    private func settingsRow(_ destination: SettingsDestination) -> some View {
        let isSelected = currentSettingsDestination == destination
        return Button {
            if !isSelected { openSettings(destination) }
        } label: {
            Label {
                Text(destination.title)
            } icon: {
                Image(systemName: destination.symbol)
            }
        }
        .buttonStyle(.gaugeRow(isSelected: isSelected))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sidebarListRow()
    }

    /// One tap for a recurring job: a new chat with the project's instruction, skills and workspace.
    func startNewChat(inProject project: String) {
        isCompactDrawerPresented = false
        coordinator.selectedSection = .chat
        Task { await chatViewModel.newConversation(inProject: project) }
    }

    func startNewChat() {
        isCompactDrawerPresented = false
        Task { await coordinator.startNewConversation() }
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
        projectSheet = target
    }

    func saveProject(_ name: String, instruction: String, setup: ProjectSetup, for target: ProjectSheetTarget) {
        projectSheet = nil
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if case .assign(let conversation) = target {
            Task {
                await chatViewModel.assignProject(trimmed, instruction: instruction, setup: setup, for: conversation)
                // The chat was sent before the project's settings were saved: send its memory choice.
                await coordinator.sync.syncIfEnabled()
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
        ProjectSetupStore().forget(project)
        Task {
            do {
                try await chatViewModel.memoryStore.forgetProject(project)
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Removing project memory")
                chatViewModel.reportError(error.localizedDescription)
            }
            await coordinator.sync.syncIfEnabled()
        }
        let members = chatViewModel.recentConversations.filter { $0.normalizedProjectName == project }
        Task {
            for conversation in members {
                await chatViewModel.setProjectName(nil, for: conversation)
            }
        }
    }
}
