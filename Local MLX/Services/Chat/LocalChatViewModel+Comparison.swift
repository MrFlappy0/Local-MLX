import Foundation

extension LocalChatViewModel {
    /// Reserves the device for a comparison: the chat model gives its memory back, and nothing
    /// else (menu bar, App Intents, local API) may load a second one until `endComparison()`.
    func beginComparison() async -> Bool {
        guard await unloadModel() else { return false }
        return operationState.begin(.comparison)
    }

    func endComparison() async {
        operationState.finish(.comparison)
        // A model chosen while comparing was queued.
        await loadPendingModelIfPossible()
    }
}
