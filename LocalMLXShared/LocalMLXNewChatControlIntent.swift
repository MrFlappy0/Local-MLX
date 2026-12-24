import AppIntents
import Foundation

extension Notification.Name {
    nonisolated static let localMLXNewChatRequested = Notification.Name("localMLX.newChatRequested")
}

/// Behind the Control Center button. It runs in the app, which is brought to the front first.
struct LocalMLXNewChatControlIntent: AppIntent {
    static let title: LocalizedStringResource = "New Chat"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .foreground }

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            NotificationCenter.default.post(name: .localMLXNewChatRequested, object: nil)
        }
        return .result()
    }
}
