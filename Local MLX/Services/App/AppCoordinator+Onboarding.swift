import Foundation

extension AppCoordinator {
    /// Goes where the introduction led.
    func finishOnboarding(_ outcome: OnboardingOutcome) {
        isFirstLaunchPresentationPresented = false
        switch outcome {
        case .skipped:
            break
        case .browseCatalog:
            selectedSection = .discover
        case .startChat(let model, let prompt):
            selectedSection = .chat
            if let prompt {
                pendingPromptDraft = ComposerModel.appending(prompt, to: pendingPromptDraft ?? "")
            }
            if let model {
                Task { await useModel(model) }
            }
        }
    }
}
