#if os(macOS)
import AppKit
import SwiftUI

struct LocalMLXCommands: Commands {
    let coordinator: AppCoordinator
    /// Menus do not receive the scene's environment, so titles are looked up with this locale.
    /// Menus added by the system (File, Edit, Window, Quit) follow the system language.
    let locale: Locale
    /// Present while a chat with messages is on screen.
    @FocusedValue(ChatFindModel.self) var chatFind

    private func title(_ key: String.LocalizationValue) -> String {
        localizedString(key, locale: locale)
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(title("New Conversation")) {
                Task { await coordinator.startNewConversation() }
            }
            .keyboardShortcut("n", modifiers: .command)
        }

        CommandGroup(after: .newItem) {
            Button(title("Command Palette")) {
                coordinator.isCommandPalettePresented.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
        }

        CommandGroup(after: .help) {
            Button(title("Keyboard Shortcuts")) {
                coordinator.isShortcutsHelpPresented = true
            }
            .keyboardShortcut("/", modifiers: .command)
        }

        CommandGroup(after: .sidebar) {
            Button(title("Chat")) {
                coordinator.selectedSection = .chat
            }
            .keyboardShortcut("1", modifiers: .command)

            Button(title("Models")) {
                coordinator.selectedSection = .models
            }
            .keyboardShortcut("2", modifiers: .command)

            Button(title("Discover")) {
                coordinator.selectedSection = .discover
            }
            .keyboardShortcut("3", modifiers: .command)

            Button(title("Documents")) {
                coordinator.selectedSection = .documents
            }
            .keyboardShortcut("4", modifiers: .command)

            Button(title("Skills")) {
                coordinator.selectedSection = .skills
            }
            .keyboardShortcut("5", modifiers: .command)

            Button(title("History")) {
                coordinator.selectedSection = .history
            }
            .keyboardShortcut("6", modifiers: .command)

            Button(title("Compare Models")) {
                coordinator.selectedSection = .compare
            }
            .keyboardShortcut("7", modifiers: .command)

            Button(title("Voice Studio")) {
                coordinator.selectedSection = .voiceStudio
            }
            .keyboardShortcut("8", modifiers: .command)

            Divider()

            Button(title("Toggle Inspector")) {
                coordinator.isInspectorPresented.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
        }

        CommandMenu(title("Chat")) {
            Button(title("Focus Message Input")) {
                coordinator.focusComposer()
            }
            .keyboardShortcut("l", modifiers: .command)

            Button(title("Find in Conversation")) {
                chatFind?.present()
            }
            .keyboardShortcut("f", modifiers: .command)
            .disabled(chatFind == nil)

            Button(title("Start a voice conversation")) {
                coordinator.selectedSection = .chat
                coordinator.isVoiceConversationPresented = true
            }

            Button(title("Regenerate Response")) {
                Task { await coordinator.chatViewModel.regenerateLatestResponse(settings: coordinator.generationSettings.settings) }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(coordinator.chatViewModel.isGenerating || !coordinator.chatViewModel.messages.contains { $0.role == .assistant })

            Button(title("Copy Last Response")) {
                if let last = coordinator.chatViewModel.messages.last(where: { $0.role == .assistant && !$0.content.isEmpty }) {
                    LocalMLXClipboard.copy(last.content)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])

            Divider()

            Button(title("Stop Generation")) {
                Task { await coordinator.chatViewModel.stopGeneration() }
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!coordinator.chatViewModel.isGenerating)
        }

        CommandMenu(title("Model")) {
            Button(title("Toggle Thinking Mode")) {
                let current = coordinator.generationSettings.settings.enableThinking
                coordinator.generationSettings.setEnableThinking(!current)
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])

            Button(title("Run Benchmark")) {
                Task {
                    _ = await coordinator.chatViewModel.runModelBenchmark(
                        settings: coordinator.generationSettings.settings
                    )
                }
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            .disabled(coordinator.chatViewModel.loadedModelID == nil || coordinator.chatViewModel.isBenchmarking || coordinator.chatViewModel.isGenerating)

            Divider()

            Button(title("Discover Hugging Face Models")) {
                coordinator.selectedSection = .discover
            }

            Button(title("Manage Models")) {
                coordinator.selectedSection = .models
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Button(title("Unload Model")) {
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

/// Shared lookup for the main window, used by the app scene and the menu bar popover.
enum MainWindowPresenter {
    /// Brings the main window forward, opening a new one when it was closed.
    static func show() {
        if !bringToFront(), let url = URL(string: "localmlx://chat") {
            NSWorkspace.shared.open(url)
        }
    }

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
