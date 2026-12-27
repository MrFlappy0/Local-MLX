import AppIntents
#if os(macOS)
import AppKit
#endif
import SwiftUI

@main
struct MyApp: App {
    @State private var coordinator: AppCoordinator
    @AppStorage(LocalMLXPreferenceKeys.interfaceLanguage) private var interfaceLanguage = "en"
    @AppStorage(LocalMLXPreferenceKeys.appearance) private var appearance = "system"
    @AppStorage(LocalMLXPreferenceKeys.showMenuBarExtra) private var showMenuBarExtra = true
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    private let textService: MacTextService
    private let quickAsk: QuickAskController
    #endif

    init() {
        let coordinator = AppCoordinator()
        _coordinator = State(initialValue: coordinator)
        AppDependencyManager.shared.add(dependency: coordinator)
        AppLock.shared.startMonitoring()
        #if os(macOS)
        textService = MacTextService(coordinator: coordinator)
        NSApplication.shared.servicesProvider = textService
        quickAsk = QuickAskController(coordinator: coordinator)
        // Unit tests host the app; they must not take over a system-wide shortcut.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            quickAsk.start()
        }
        #endif
    }

    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var body: some Scene {
        WindowGroup("Local MLX", id: "main") {
            ContentView(coordinator: coordinator)
                .appLockGate()
                .onChange(of: AppLock.shared.isEnabled) { _, isEnabled in
                    // Turning the lock off brings chats back to Spotlight, when that is on.
                    guard !isEnabled, UserDefaults.standard.bool(forKey: SpotlightIndexer.enabledKey) else { return }
                    Task {
                        await SpotlightIndexer.update(coordinator.chatViewModel.recentConversations, enabled: true)
                    }
                }
                .environment(\.locale, selectedLocale)
                .environment(\.layoutDirection, selectedLayoutDirection)
                .preferredColorScheme(preferredColorScheme)
                #if os(macOS)
                .frame(minWidth: 920, minHeight: 620)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1_240, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            // Menu commands could copy a reply or change the chat behind the lock screen.
            if !AppLock.shared.isLocked {
                LocalMLXCommands(coordinator: coordinator, locale: selectedLocale)
            }
        }
        #endif

        #if os(macOS)
        MenuBarExtra(isInserted: menuBarInsertedBinding) {
            MenuBarPopoverView(coordinator: coordinator)
                .environment(\.locale, selectedLocale)
                .environment(\.layoutDirection, selectedLayoutDirection)
                .preferredColorScheme(preferredColorScheme)
        } label: {
            MenuBarStatusIcon(chat: coordinator.chatViewModel)
        }
        .menuBarExtraStyle(.window)

        Settings {
            AppSettingsView(
                coordinator: coordinator,
                onOpenModels: { openMainWindowSection(.models) },
                onOpenHistory: { openMainWindowSection(.history) },
                onOpenGeneration: { openMainWindowSection(.settingsGeneration) },
                onOpenLocalAPI: { openMainWindowSection(.settingsLocalAPI) }
            )
            .appLockGate()
            .environment(\.locale, selectedLocale)
            .environment(\.layoutDirection, selectedLayoutDirection)
            .preferredColorScheme(preferredColorScheme)
            .frame(minWidth: 740, idealWidth: 840, minHeight: 540, idealHeight: 640)
        }
        #endif
    }

    #if os(macOS)
    private func openMainWindowSection(_ section: AppSection) {
        coordinator.selectedSection = section
        if !MainWindowPresenter.bringToFront() {
            // The main window was closed: reopen it so the requested section is actually shown.
            openWindow(id: "main")
        }
    }

    private var menuBarInsertedBinding: Binding<Bool> {
        Binding(
            get: { !isRunningUnitTests && showMenuBarExtra },
            set: { newValue in
                guard !isRunningUnitTests, showMenuBarExtra != newValue else { return }
                showMenuBarExtra = newValue
            }
        )
    }
    #endif

    /// Arabic reads right to left even when the system language doesn't.
    private var selectedLayoutDirection: LayoutDirection {
        selectedLocale.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    private var selectedLocale: Locale {
        AppLanguage.locale(for: interfaceLanguage)
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }
}
