#if os(iOS)
import SwiftUI
import WidgetKit

struct IOSRootView<DetailContent: View, SidebarContent: View>: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var isCompactHistoryPresented: Bool
    let onOpenHistory: () -> Void
    @ViewBuilder let sidebarContent: () -> SidebarContent
    @ViewBuilder let detailContent: (AppSection?) -> DetailContent

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var settingsPath: [AppSection] = []
    @State private var modelsPath: [AppSection] = []

    private var chatViewModel: LocalChatViewModel { coordinator.chatViewModel }

    private static func isSettingsSubSection(_ section: AppSection) -> Bool {
        switch section {
        case .settingsGeneration, .settingsLocalAPI, .compare, .skills:
            return true
        case .chat, .discover, .documents, .models, .settings, .history:
            return false
        }
    }

    private var compactTabSelection: Binding<AppSection> {
        Binding(
            get: {
                switch coordinator.selectedSection {
                case .chat, .models, .history, .settings:
                    return coordinator.selectedSection ?? .chat
                case .discover, .documents:
                    return .models
                case .compare, .skills, .settingsGeneration, .settingsLocalAPI, nil:
                    return .settings
                }
            },
            set: { next in
                if next == .settings {
                    settingsPath = []
                }
                if next == .models {
                    modelsPath = []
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
                NavigationStack(path: $modelsPath) {
                    detailContent(.models)
                        .navigationDestination(for: AppSection.self) { section in
                            detailContent(section)
                        }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Menu {
                                    Button("Discover", systemImage: "globe") {
                                        coordinator.selectedSection = .discover
                                    }
                                    Button("Documents", systemImage: "doc.text.magnifyingglass") {
                                        coordinator.selectedSection = .documents
                                    }
                                } label: {
                                    Label("More", systemImage: "ellipsis.circle")
                                }
                            }
                        }
                }
                .onChange(of: coordinator.selectedSection) { _, newValue in
                    syncModelsPath(with: newValue)
                }
                .onChange(of: modelsPath) { _, newPath in
                    if newPath.isEmpty,
                       let current = coordinator.selectedSection,
                       current == .discover || current == .documents {
                        coordinator.selectedSection = .models
                    }
                }
            }

            Tab("History", systemImage: "clock.arrow.circlepath", value: AppSection.history) {
                NavigationStack {
                    detailContent(.history)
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

    private func syncModelsPath(with section: AppSection?) {
        guard let section else { return }
        if section == .discover || section == .documents {
            if modelsPath.last != section {
                modelsPath = [section]
            }
        } else if !modelsPath.isEmpty {
            modelsPath = []
        }
    }

    private func syncSettingsPath(with section: AppSection?) {
        guard let section else { return }
        if Self.isSettingsSubSection(section) {
            if settingsPath.last != section {
                settingsPath = [section]
            }
        } else if !settingsPath.isEmpty {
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
