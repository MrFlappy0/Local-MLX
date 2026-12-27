import Foundation

/// The Live Activity that follows a model load or a reply. It does nothing where ActivityKit
/// isn't available, so the chat code carries no platform conditions.
@MainActor
struct GenerationActivity {
    #if os(iOS) && canImport(ActivityKit)
    private let manager = LocalMLXLiveActivityManager()
    #endif

    /// The Lock Screen shows the activity, so a locked app keeps the chat's title to itself.
    private func shown(_ title: String) -> String {
        UserDefaults.standard.bool(forKey: LocalMLXPreferenceKeys.appLockEnabled) ? "Local MLX" : title
    }

    func startLoading(modelName: String, conversationTitle: String) {
        #if os(iOS) && canImport(ActivityKit)
        manager.start(modelName: modelName, conversationTitle: shown(conversationTitle), phase: .loading)
        #endif
    }

    func startReply(modelName: String, conversationTitle: String) {
        #if os(iOS) && canImport(ActivityKit)
        manager.start(modelName: modelName, conversationTitle: shown(conversationTitle), phase: .generating)
        #endif
    }

    func update(isThinking: Bool, generatedCharacters: Int, tokensPerSecond: Double?, conversationTitle: String) {
        #if os(iOS) && canImport(ActivityKit)
        manager.update(
            phase: isThinking ? .thinking : .generating,
            generatedCharacters: generatedCharacters,
            tokensPerSecond: tokensPerSecond,
            conversationTitle: shown(conversationTitle)
        )
        #endif
    }

    func finish(generatedCharacters: Int, tokensPerSecond: Double?, conversationTitle: String) {
        #if os(iOS) && canImport(ActivityKit)
        manager.finish(
            generatedCharacters: generatedCharacters,
            tokensPerSecond: tokensPerSecond,
            conversationTitle: shown(conversationTitle)
        )
        #endif
    }

    func end() {
        #if os(iOS) && canImport(ActivityKit)
        manager.endImmediately()
        #endif
    }
}
