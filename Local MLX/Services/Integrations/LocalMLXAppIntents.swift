import AppIntents
import Foundation
import FoundationModels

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

struct TransformTextWithLocalMLXIntent: AppIntent {
    static let title: LocalizedStringResource = "Transform Text with Local MLX"
    static let description = IntentDescription("Summarize, translate, or analyze text privately on this device with Local MLX.")
    static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Text")
    var text: String

    @Parameter(title: "Instruction", default: "Summarize this text clearly and concisely.")
    var instruction: String

    @Dependency var coordinator: AppCoordinator

    func perform() async throws -> some IntentResult {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return .result() }
        let trimmedInstruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = trimmedInstruction.isEmpty
            ? trimmedText
            : "\(trimmedInstruction)\n\n\(trimmedText)"
        await coordinator.sendQuickPromptFromMenuBar(prompt)
        return .result()
    }
}

/// Answers inside Shortcuts without opening the app. It uses Apple's on-device model, because
/// iOS doesn't let a background app run a downloaded model on the GPU.
struct AnswerWithLocalMLXIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Answer from Local MLX"
    static let description = IntentDescription("Return an answer to your shortcut, using Apple's on-device model, without opening the app.")
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Prompt")
    var prompt: String

    @Parameter(title: "Text")
    var text: String?

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let request = [prompt, text ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        guard !request.isEmpty else { return .result(value: "") }
        let availability = AppleModelAvailability.current
        guard availability == .available else { throw AppleModelError.unavailable(availability) }

        var memory = ""
        if MemoryPreferenceKeys.isOn(MemoryPreferenceKeys.enabled) {
            memory = MemoryExtractor.addendum(for: (try? await LocalMemoryStore.shared.entries()) ?? [])
        }
        let session = LanguageModelSession(model: .default, instructions: memory)
        do {
            return .result(value: try await session.respond(to: request).content)
        } catch {
            throw AppleModelError.readable(error)
        }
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
            intent: AnswerWithLocalMLXIntent(),
            phrases: [
                "Get an answer from \(.applicationName)",
            ],
            shortTitle: "Get Answer",
            systemImageName: "text.bubble"
        )
        AppShortcut(
            intent: SummarizeFileIntent(),
            phrases: [
                "Summarize a file with \(.applicationName)",
            ],
            shortTitle: "Summarize File",
            systemImageName: "doc.text.magnifyingglass"
        )
        AppShortcut(
            intent: OpenModelsIntent(),
            phrases: [
                "Open models in \(.applicationName)",
            ],
            shortTitle: "Models",
            systemImageName: "square.stack.3d.up"
        )
        AppShortcut(
            intent: TransformTextWithLocalMLXIntent(),
            phrases: [
                "Summarize with \(.applicationName)",
                "Analyze text in \(.applicationName)",
            ],
            shortTitle: "Transform Text",
            systemImageName: "text.badge.sparkles"
        )
    }
}
