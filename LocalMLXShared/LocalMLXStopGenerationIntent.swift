import AppIntents
import Foundation

extension Notification.Name {
    nonisolated static let localMLXStopGenerationRequested = Notification.Name("localMLX.stopGenerationRequested")
}

#if os(iOS)
struct StopGenerationIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Generation"
    static let description = IntentDescription("Stop the active Local MLX response generation.")

    func perform() async throws -> some IntentResult {
        LocalMLXWidgetSnapshotStore.sharedDefaults().set(true, forKey: "localMLX.stopRequested")
        await MainActor.run {
            NotificationCenter.default.post(name: .localMLXStopGenerationRequested, object: nil)
        }
        return .result()
    }
}
#endif
