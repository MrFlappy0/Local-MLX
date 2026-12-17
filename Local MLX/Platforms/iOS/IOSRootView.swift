#if os(iOS)
import SwiftUI
import WidgetKit

struct IOSRootView<DetailContent: View, SidebarContent: View>: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var isCompactHistoryPresented: Bool
    let onToggleDictation: (Binding<String>) -> Void
    let onOpenHistory: () -> Void
    @ViewBuilder let sidebarContent: () -> SidebarContent
    @ViewBuilder let detailContent: (AppSection?) -> DetailContent

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var settingsPath: [AppSection] = []

    private var chatViewModel: LocalChatViewModel { coordinator.chatViewModel }

    private static func isSettingsSubSection(_ section: AppSection) -> Bool {
        switch section {
        case .settingsGeneration, .settingsLocalAPI, .compare, .history, .skills:
            return true
        case .chat, .discover, .documents, .models, .settings:
            return false
        }
    }

    private var compactTabSelection: Binding<AppSection> {
        Binding(
            get: {
                switch coordinator.selectedSection {
                case .chat, .discover, .documents, .models, .settings:
                    return coordinator.selectedSection ?? .chat
                case .compare, .history, .skills, .settingsGeneration, .settingsLocalAPI, nil:
                    return .settings
                }
            },
            set: { next in
                if next == .settings {
                    settingsPath = []
                }
                coordinator.selectedSection = next
            }
        )
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                compactTabShell
            } else {
                regularSplitShell
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                Task { await chatViewModel.handleBackgroundTransition() }
                WidgetCenter.shared.reloadAllTimelines()
            case .active:
                Task {
                    await chatViewModel.refreshMemorySnapshot()
                    await coordinator.refreshICloudAvailability()
                }
            default:
                break
            }
        }
    }

    private var compactTabShell: some View {
        TabView(selection: compactTabSelection) {
            Tab("Chat", systemImage: "bubble.left.and.bubble.right", value: AppSection.chat) {
                NavigationStack {
                    detailContent(.chat)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button {
                                    isCompactHistoryPresented = true
                                } label: {
                                    Label("Recent Chats", systemImage: "clock.arrow.circlepath")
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
            }

            Tab("Models", systemImage: "square.stack.3d.up", value: AppSection.models) {
                NavigationStack {
                    detailContent(.models)
                }
            }

            Tab("Discover", systemImage: "globe", value: AppSection.discover) {
                NavigationStack {
                    detailContent(.discover)
                }
            }

            Tab("Documents", systemImage: "doc.text.magnifyingglass", value: AppSection.documents) {
                NavigationStack {
                    detailContent(.documents)
                }
            }

            Tab("Settings", systemImage: "gearshape", value: AppSection.settings) {
                NavigationStack(path: $settingsPath) {
                    detailContent(.settings)
                        .navigationDestination(for: AppSection.self) { section in
                            detailContent(section)
                        }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Menu {
                                    Button("History", systemImage: "clock.arrow.circlepath") {
                                        coordinator.selectedSection = .history
                                    }
                                    Button("Skills", systemImage: "sparkles.rectangle.stack") {
                                        coordinator.selectedSection = .skills
                                    }
                                    Button("Compare Models", systemImage: "rectangle.split.2x1") {
                                        coordinator.selectedSection = .compare
                                    }
                                } label: {
                                    Label("More", systemImage: "ellipsis.circle")
                                }
                            }
                        }
                }
                .onAppear {
                    syncSettingsPath(with: coordinator.selectedSection)
                }
                .onChange(of: coordinator.selectedSection) { _, newValue in
                    syncSettingsPath(with: newValue)
                }
                .onChange(of: settingsPath) { _, newPath in
                    if newPath.isEmpty,
                       let current = coordinator.selectedSection,
                       Self.isSettingsSubSection(current) {
                        coordinator.selectedSection = .settings
                    }
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: $isCompactHistoryPresented) {
            NavigationStack {
                sidebarContent()
                    .navigationTitle("Recent Chats")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("All History") {
                                isCompactHistoryPresented = false
                                onOpenHistory()
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isCompactHistoryPresented = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func syncSettingsPath(with section: AppSection?) {
        guard let section else { return }
        if Self.isSettingsSubSection(section) {
            if settingsPath.last != section {
                settingsPath = [section]
            }
        } else if section == .settings, !settingsPath.isEmpty {
            settingsPath = []
        }
    }

    private var regularSplitShell: some View {
        NavigationSplitView {
            sidebarContent()
                .navigationTitle("Local MLX")
        } detail: {
            detailContent(coordinator.selectedSection)
        }
        .navigationSplitViewStyle(.balanced)
    }
}
#endif
