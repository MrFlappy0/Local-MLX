import AppIntents
import SwiftUI

@main
struct MyApp: App {
    @State private var coordinator: AppCoordinator
    @AppStorage("localMLX.interfaceLanguage") private var interfaceLanguage = "en"
    @AppStorage("localMLX.appearance") private var appearance = "system"
    @AppStorage("localMLX.showMenuBarExtra") private var showMenuBarExtra = true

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
        .defaultSize(width: 1_220, height: 800)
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
            TabView {
                Tab("General", systemImage: "gearshape") {
                    AppSettingsView(
                        coordinator: coordinator,
                        onOpenModels: { coordinator.selectedSection = .models },
                        onOpenHistory: { coordinator.selectedSection = .history },
                        onOpenGeneration: { coordinator.selectedSection = .settingsGeneration },
                        onOpenLocalAPI: { coordinator.selectedSection = .settingsLocalAPI }
                    )
                }
                Tab("Generation", systemImage: "slider.horizontal.3") {
                    GenerationSettingsView(store: coordinator.generationSettings)
                }
                Tab("Local API", systemImage: "network") {
                    LocalAPIServerSettingsView(server: coordinator.localAPIServer)
                }
            }
            .environment(\.locale, selectedLocale)
            .preferredColorScheme(preferredColorScheme)
            .frame(minWidth: 680, minHeight: 520)
        }
        #endif
    }

    #if os(macOS)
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

        CommandGroup(after: .sidebar) {
            Button("Chat") {
                coordinator.selectedSection = .chat
            }
            .keyboardShortcut("1", modifiers: .command)

            Button("Discover") {
                coordinator.selectedSection = .discover
            }
            .keyboardShortcut("2", modifiers: .command)

            Button("Models") {
                coordinator.selectedSection = .models
            }
            .keyboardShortcut("3", modifiers: .command)

            Button("Documents") {
                coordinator.selectedSection = .documents
            }
            .keyboardShortcut("4", modifiers: .command)

            Button("History") {
                coordinator.selectedSection = .history
            }
            .keyboardShortcut("5", modifiers: .command)

            Button("Compare Models") {
                coordinator.selectedSection = .compare
            }
            .keyboardShortcut("6", modifiers: .command)

            Divider()

            Button("Toggle Inspector") {
                coordinator.isInspectorPresented.toggle()
            }
            .keyboardShortcut("i", modifiers: .command)

            Button("Focus Message Input") {
                coordinator.focusComposer()
            }
            .keyboardShortcut("l", modifiers: .command)

            Button("Copy Last Response") {
                if let last = coordinator.chatViewModel.messages.last(where: { $0.role == .assistant && !$0.content.isEmpty }) {
                    LocalMLXClipboard.copy(last.content)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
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

            Divider()

            Button("Stop Generation") {
                Task { await coordinator.chatViewModel.stopGeneration() }
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!coordinator.chatViewModel.isGenerating)
        }
    }
}
#endif
