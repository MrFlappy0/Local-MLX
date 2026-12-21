import AppIntents
#if os(macOS)
import AppKit
#endif
import SwiftUI

@main
struct MyApp: App {
    @State private var coordinator: AppCoordinator
    @AppStorage("localMLX.interfaceLanguage") private var interfaceLanguage = "en"
    @AppStorage("localMLX.appearance") private var appearance = "system"
    @AppStorage("localMLX.showMenuBarExtra") private var showMenuBarExtra = true
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    init() {
        let coordinator = AppCoordinator()
        _coordinator = State(initialValue: coordinator)
        AppDependencyManager.shared.add(dependency: coordinator)
    }

    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var body: some Scene {
        WindowGroup("Local MLX", id: "main") {
            ContentView(coordinator: coordinator)
                .environment(\.locale, selectedLocale)
                .preferredColorScheme(preferredColorScheme)
                #if os(macOS)
                .frame(minWidth: 920, minHeight: 620)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1_240, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            LocalMLXCommands(coordinator: coordinator)
        }
        #endif

        #if os(macOS)
        MenuBarExtra("Local MLX", systemImage: "cpu.fill", isInserted: menuBarInsertedBinding) {
            MenuBarPopoverView(coordinator: coordinator)
                .environment(\.locale, selectedLocale)
                .preferredColorScheme(preferredColorScheme)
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
            .environment(\.locale, selectedLocale)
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

    private var selectedLocale: Locale {
        switch interfaceLanguage {
        case "fr": Locale(identifier: "fr")
        case "en": Locale(identifier: "en")
        default: Locale.current
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }
}

#if os(macOS)
private struct LocalMLXCommands: Commands {
    let coordinator: AppCoordinator

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Conversation") {
                Task { await coordinator.startNewConversation() }
            }
            .keyboardShortcut("n", modifiers: .command)
        }

        CommandGroup(after: .newItem) {
            Button("Command Palette") {
                coordinator.isCommandPalettePresented.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
        }

        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") {
                coordinator.isShortcutsHelpPresented = true
            }
            .keyboardShortcut("/", modifiers: .command)
        }

        CommandGroup(after: .sidebar) {
            Button("Chat") {
                coordinator.selectedSection = .chat
            }
            .keyboardShortcut("1", modifiers: .command)

            Button("Models") {
                coordinator.selectedSection = .models
            }
            .keyboardShortcut("2", modifiers: .command)

            Button("Discover") {
                coordinator.selectedSection = .discover
            }
            .keyboardShortcut("3", modifiers: .command)

            Button("Documents") {
                coordinator.selectedSection = .documents
            }
            .keyboardShortcut("4", modifiers: .command)

            Button("Skills") {
                coordinator.selectedSection = .skills
            }
            .keyboardShortcut("5", modifiers: .command)

            Button("History") {
                coordinator.selectedSection = .history
            }
            .keyboardShortcut("6", modifiers: .command)

            Button("Compare Models") {
                coordinator.selectedSection = .compare
            }
            .keyboardShortcut("7", modifiers: .command)

            Divider()

            Button("Toggle Inspector") {
                coordinator.isInspectorPresented.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
        }

        CommandMenu("Chat") {
            Button("Focus Message Input") {
                coordinator.focusComposer()
            }
            .keyboardShortcut("l", modifiers: .command)

            Button("Regenerate Response") {
                Task { await coordinator.chatViewModel.regenerateLatestResponse(settings: coordinator.generationSettings.settings) }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(coordinator.chatViewModel.isGenerating || !coordinator.chatViewModel.messages.contains { $0.role == .assistant })

            Button("Copy Last Response") {
                if let last = coordinator.chatViewModel.messages.last(where: { $0.role == .assistant && !$0.content.isEmpty }) {
                    LocalMLXClipboard.copy(last.content)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])

            Divider()

            Button("Stop Generation") {
                Task { await coordinator.chatViewModel.stopGeneration() }
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!coordinator.chatViewModel.isGenerating)
        }

        CommandMenu("Model") {
            Button("Toggle Thinking Mode") {
                let current = coordinator.generationSettings.settings.enableThinking
                coordinator.generationSettings.setEnableThinking(!current)
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])

            Button("Run Benchmark") {
                Task {
                    _ = await coordinator.chatViewModel.runModelBenchmark(
                        settings: coordinator.generationSettings.settings
                    )
                }
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            .disabled(coordinator.chatViewModel.loadedModelID == nil || coordinator.chatViewModel.isBenchmarking || coordinator.chatViewModel.isGenerating)

            Divider()

            Button("Discover Hugging Face Models") {
                coordinator.selectedSection = .discover
            }

            Button("Manage Models") {
                coordinator.selectedSection = .models
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Button("Unload Model") {
                Task { _ = await coordinator.chatViewModel.unloadModel() }
            }
            .keyboardShortcut("u", modifiers: [.command, .shift])
            .disabled(coordinator.chatViewModel.loadedModelID == nil)

            if !coordinator.modelLibrary.models.isEmpty {
                Divider()

                ForEach(Array(coordinator.modelLibrary.models.prefix(3).enumerated()), id: \.element.id) { index, model in
                    Button(model.name) {
                        coordinator.modelLibrary.selectModel(model)
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.command, .option])
                    .disabled(coordinator.chatViewModel.isGenerating)
                }
            }
        }
    }
}
#endif

#if os(macOS)
/// Shared lookup for the main window, used by the app scene and the menu bar popover.
enum MainWindowPresenter {
    /// Activates the app and brings the main window forward. Returns false when the window was closed.
    static func bringToFront() -> Bool {
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard let window = NSApplication.shared.windows.first(where: {
            $0.canBecomeMain && !($0.identifier?.rawValue.localizedCaseInsensitiveContains("settings") ?? false)
        }) else {
            return false
        }
        window.makeKeyAndOrderFront(nil)
        return true
    }
}
#endif
