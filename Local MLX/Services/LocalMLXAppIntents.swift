import AppIntents
import Foundation

struct AskLocalMLXIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Local MLX"
    static let description = IntentDescription("Send a prompt to your selected local model in Local MLX.")
    static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Prompt")
    var prompt: String

    @Dependency var coordinator: AppCoordinator

    func perform() async throws -> some IntentResult {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .result() }
        await coordinator.sendQuickPromptFromMenuBar(trimmed)
        return .result()
    }
}

struct OpenNewChatIntent: AppIntent {
    static let title: LocalizedStringResource = "New Conversation"
    static let description = IntentDescription("Open Local MLX and start a new private conversation.")
    static var supportedModes: IntentModes { .foreground }

    @Dependency var coordinator: AppCoordinator

    func perform() async throws -> some IntentResult {
        await coordinator.startNewConversation()
        return .result()
    }
}

struct OpenModelsIntent: AppIntent {
    static let title: LocalizedStringResource = "Manage Models"
    static let description = IntentDescription("Open your local model library in Local MLX.")
    static var supportedModes: IntentModes { .foreground }

    @Dependency var coordinator: AppCoordinator

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            coordinator.selectedSection = .models
        }
        return .result()
    }
}

struct LocalMLXAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenNewChatIntent(),
            phrases: [
                "New conversation in \(.applicationName)",
                "Start local chat in \(.applicationName)",
            ],
            shortTitle: "New Chat",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: AskLocalMLXIntent(),
            phrases: [
                "Ask \(.applicationName)",
            ],
            shortTitle: "Ask Local MLX",
            systemImageName: "cpu.fill"
        )
        AppShortcut(
            intent: OpenModelsIntent(),
            phrases: [
                "Open models in \(.applicationName)",
            ],
            shortTitle: "Models",
            systemImageName: "square.stack.3d.up"
        )
    }
}
