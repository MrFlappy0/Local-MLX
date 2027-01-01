#if os(iOS)
import SwiftUI
import WidgetKit

/// iPhone: the chat fills the screen, chats live in a sliding drawer and settings in a sheet.
/// iPad in regular width: the same split layout as the Mac.
struct IOSRootView<DetailContent: View, SidebarContent: View>: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var isDrawerPresented: Bool
    @Binding var search: String
    let onNewChat: () -> Void
    @ViewBuilder let sidebarContent: () -> SidebarContent
    @ViewBuilder let detailContent: (AppSection?) -> DetailContent

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settingsPath: [SettingsDestination] = []
    @FocusState private var isSearchFocused: Bool

    private var chatViewModel: LocalChatViewModel { coordinator.chatViewModel }

    /// What stays on screen behind the drawer and the settings sheet.
    private var mainSection: AppSection {
        switch coordinator.selectedSection {
        case .compare: .compare
        case .history: .history
        case .voiceStudio: .voiceStudio
        default: .chat
        }
    }

    private var isSettingsPresented: Binding<Bool> {
        Binding(
            get: { coordinator.selectedSection?.isSettingsArea ?? false },
            set: { isPresented in
                if !isPresented {
                    coordinator.selectedSection = .chat
                }
            }
        )
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                compactShell
            } else {
                regularSplitShell
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                coordinator.speechInput.cancelListening()
                coordinator.comparison.cancel()
                // The audio background mode is for recording: reading aloud stops with the screen.
                if !MeetingRecorder.shared.isActive { ResponseSpeechCoordinator.shared.stop() }
                // Asks for the few seconds needed to stop cleanly.
                let assertion = BackgroundAssertion("Background transition")
                Task {
                    await chatViewModel.handleBackgroundTransition()
                    assertion.end()
                }
                WidgetCenter.shared.reloadAllTimelines()
            case .active:
                Task {
                    await chatViewModel.refreshMemorySnapshot()
                    await coordinator.sync.refreshAvailability()
                }
            default:
                break
            }
        }
    }

    private var compactShell: some View {
        GeometryReader { geometry in
            let drawerWidth = min(geometry.size.width * 0.82, 360)
            ZStack(alignment: .leading) {
                drawer
                    .gesture(drawerDrag)
                    .frame(width: drawerWidth)
                    .accessibilityHidden(!isDrawerPresented)

                mainScreen
                    .overlay {
                        if isDrawerPresented {
                            Color.black.opacity(0.12)
                                .ignoresSafeArea()
                                .onTapGesture { setDrawer(false) }
                                .gesture(drawerDrag)
                                .accessibilityLabel("Close Chats")
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    // Only this edge opens the drawer, so rows keep their own swipe actions.
                    .overlay(alignment: .leading) {
                        if !isDrawerPresented {
                            Color.clear
                                .frame(width: 16)
                                .contentShape(Rectangle())
                                .gesture(drawerDrag)
                                .accessibilityHidden(true)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: isDrawerPresented ? 36 : 0, style: .continuous))
                    .shadow(color: .black.opacity(isDrawerPresented ? 0.12 : 0), radius: 18)
                    .offset(x: isDrawerPresented ? drawerWidth : 0)
                    .accessibilityHidden(isDrawerPresented)
            }
            .background(LocalMLXTheme.canvasBackground)
        }
        .sheet(isPresented: isSettingsPresented) {
            settingsSheet
        }
    }

    private var drawerDrag: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width > 70, value.startLocation.x < 40 {
                    setDrawer(true)
                } else if value.translation.width < -70, isDrawerPresented {
                    setDrawer(false)
                }
            }
    }

    private func setDrawer(_ isPresented: Bool) {
        withAnimation(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.standard, reduceMotion: reduceMotion)) {
            isDrawerPresented = isPresented
        }
    }

    private var mainScreen: some View {
        NavigationStack {
            detailContent(mainSection)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            setDrawer(true)
                        } label: {
                            Label("Chats", systemImage: "line.3.horizontal")
                        }
                        .tint(.primary)
                    }
                    if mainSection == .history {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { coordinator.selectedSection = .chat }
                        }
                    }
                }
        }
        .background(LocalMLXTheme.canvasBackground)
    }

    private var drawer: some View {
        VStack(spacing: 0) {
            Text("Local MLX")
                .font(.title2.weight(.bold))
                .foregroundStyle(LocalMLXTheme.Ink.primary)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)

            sidebarContent()
                .scrollContentBackground(.hidden)

            drawerMemory

            drawerBar
        }
        .background(LocalMLXTheme.Surface.sidebar)
        .onChange(of: isDrawerPresented) { _, isPresented in
            if !isPresented { isSearchFocused = false }
        }
    }

    private var drawerMemory: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(LocalMLXTheme.hairline)
                .frame(height: 1)
            DeviceMemoryFooter(
                viewModel: chatViewModel,
                settings: coordinator.generationSettings.settings,
                onOpenRuntimeSettings: {
                    setDrawer(false)
                    coordinator.settingsCategory = .performance
                    coordinator.selectedSection = .settings
                }
            )
            .padding(.horizontal, LocalMLXTheme.Spacing.sm)
            .padding(.top, LocalMLXTheme.Spacing.xs)
        }
    }

    /// Settings, search and a new chat, within reach of the thumb.
    private var drawerBar: some View {
        HStack(spacing: 10) {
            Button {
                setDrawer(false)
                coordinator.settingsCategory = .general
                coordinator.selectedSection = .settings
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .tint(.primary)
            .accessibilityLabel("Settings")

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search", text: $search)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                if !search.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .glassEffect(.regular.interactive(), in: .capsule)

            Button {
                setDrawer(false)
                search = ""
                onNewChat()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.title3)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glassProminent)
            .tint(LocalMLXTheme.accentFill)
            .buttonBorderShape(.circle)
            .accessibilityLabel("New Chat")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var settingsSheet: some View {
        NavigationStack(path: $settingsPath) {
            List {
                ForEach(SettingsGroup.all) { group in
                    Section(group.title) {
                        ForEach(group.destinations) { destination in
                            NavigationLink(value: destination) {
                                Label {
                                    Text(destination.title)
                                } icon: {
                                    SettingsIconTile(destination: destination)
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .localizedNavigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) {
                        coordinator.selectedSection = .chat
                    }
                    .buttonStyle(.glass)
                    .tint(.primary)
                }
            }
            .navigationDestination(for: SettingsDestination.self) { destination in
                settingsPage(destination)
            }
        }
        .onAppear { syncSettingsPath() }
        .onChange(of: coordinator.selectedSection) { _, _ in syncSettingsPath() }
        .onChange(of: coordinator.settingsCategory) { _, _ in syncSettingsPath() }
        .onChange(of: settingsPath) { previous, path in
            // Back on the list, so asking for the same page again pushes it again.
            guard path.isEmpty, !previous.isEmpty, coordinator.selectedSection?.isSettingsArea == true else { return }
            coordinator.settingsCategory = .general
            coordinator.selectedSection = .settings
        }
        .onDisappear { settingsPath = [] }
    }

    @ViewBuilder
    private func settingsPage(_ destination: SettingsDestination) -> some View {
        switch destination {
        case .category(let category):
            AppSettingsView(
                coordinator: coordinator,
                externalCategory: category,
                onOpenModels: { coordinator.selectedSection = .models },
                onOpenHistory: { coordinator.selectedSection = .history },
                onOpenGeneration: { coordinator.selectedSection = .settingsGeneration },
                onOpenLocalAPI: { coordinator.selectedSection = .settingsLocalAPI }
            )
        case .section(let section):
            detailContent(section)
        }
    }

    /// Pushes the page asked for from outside the list (deep link, command palette, chat shortcuts).
    private func syncSettingsPath() {
        guard let section = coordinator.selectedSection, section.isSettingsArea else { return }
        // The plain settings root keeps whatever the user is browsing.
        if section == .settings, coordinator.settingsCategory == .general { return }
        guard let destination = SettingsDestination.current(section: section, category: coordinator.settingsCategory),
              settingsPath.last != destination
        else { return }
        settingsPath = [destination]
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
