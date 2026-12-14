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

    private var chatViewModel: LocalChatViewModel { coordinator.chatViewModel }

    private var compactTabSelection: Binding<AppSection> {
        Binding(
            get: {
                switch coordinator.selectedSection {
                case .chat, .discover, .documents, .models, .settings:
                    return coordinator.selectedSection ?? .chat
                case .compare, .history, .settingsGeneration, .settingsLocalAPI, nil:
                    return .settings
                }
            },
            set: { next in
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
                Task { await chatViewModel.refreshMemorySnapshot() }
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

            Tab("Models", systemImage: "square.stack.3d.up", value: AppSection.models) {
                NavigationStack {
                    detailContent(.models)
                }
            }

            Tab("Settings", systemImage: "gearshape", value: AppSection.settings) {
                NavigationStack {
                    Group {
                        if coordinator.selectedSection == .settingsGeneration
                            || coordinator.selectedSection == .settingsLocalAPI
                            || coordinator.selectedSection == .compare
                            || coordinator.selectedSection == .history {
                            detailContent(coordinator.selectedSection)
                                .toolbar {
                                    ToolbarItem(placement: .topBarLeading) {
                                        Button("Settings") {
                                            coordinator.selectedSection = .settings
                                        }
                                    }
                                }
                        } else {
                            detailContent(.settings)
                        }
                    }
                    .toolbar {
                        if coordinator.selectedSection == .settings {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button {
                                    coordinator.selectedSection = .compare
                                } label: {
                                    Label("Compare", systemImage: "rectangle.split.2x1")
                                }
                            }
                        }
                    }
                }
            }
        }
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

    private var regularSplitShell: some View {
        NavigationSplitView {
            sidebarContent()
        } detail: {
            detailContent(coordinator.selectedSection)
        }
        .navigationSplitViewStyle(.balanced)
    }
}
#endif
