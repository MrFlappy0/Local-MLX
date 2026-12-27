import Foundation

/// The order of the introduction and what each choice leads to, kept apart from its drawing.
nonisolated enum OnboardingStep: Int, CaseIterable, Sendable {
    case wake, avatar, goal, preferences, model

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}

/// What the person wants to do first, with the model suited to it.
nonisolated enum OnboardingGoal: String, CaseIterable, Identifiable, Sendable {
    case chat, code, documents, images

    var id: String { rawValue }

    var useCase: ModelSetupUseCase {
        switch self {
        case .chat: .quickChat
        case .code: .coding
        case .documents: .documents
        case .images: .vision
        }
    }

    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.bubble.right.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .documents: "doc.text.fill"
        case .images: "photo.fill"
        }
    }

    /// A first question, waiting in the composer when the introduction ends.
    var firstPrompt: String {
        switch self {
        case .chat: localizedString("Give me three ideas for a relaxing evening.")
        case .code: localizedString("Explain what a closure is, with a short example.")
        case .documents: localizedString("How do you summarize a long report well?")
        case .images: localizedString("What can you tell me about a photo I attach?")
        }
    }

    func recommendation(
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        platform: ModelExecutionPlatform = .current
    ) -> RecommendedModel? {
        DeviceModelRecommendations
            .models(physicalMemoryBytes: physicalMemoryBytes, platform: platform)
            .first { $0.useCase == useCase }
    }
}

/// How the introduction ended.
nonisolated enum OnboardingOutcome: Equatable, Sendable {
    case skipped
    case browseCatalog
    /// Open the chat on this model, with a question ready to send.
    case startChat(model: LocalModel?, prompt: String?)
}
