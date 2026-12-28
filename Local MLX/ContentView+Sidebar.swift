import SwiftUI

/// The sidebar shell and the settings list; the chat history is in `ContentView+ChatSidebar`.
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
            sidebarAction("Chat", symbol: "arrow.left") {
                coordinator.selectedSection = .chat
            }
            .help("Back to the chat")

            ForEach(SettingsGroup.all) { group in
                Section {
                    ForEach(group.destinations) { settingsRow($0) }
                } header: {
                    sidebarGroupHeader(group.title)
                }
            }
        }
        .listStyle(.sidebar)
        .listItemTint(.monochrome)
    }

    var sidebarFooter: some View {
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
                SettingsIconTile(destination: destination)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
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

    func sidebarAction(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    /// One header style for every sidebar group.
    func sidebarGroupHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(LocalMLXTheme.Typography.sectionLabel)
            .foregroundStyle(.primary.opacity(0.75))
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}
