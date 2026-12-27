import AppIntents
import Foundation

/// What the buttons of the widgets and controls ask the app to do. These are App Intents and not
/// links on purpose: only a tap runs them, while a URL can be opened by anything.
nonisolated enum LocalMLXQuickAction: String, CaseIterable, Sendable {
    case talk
    case write
    case summarizeClipboard

    private static let userInfoKey = "action"

    init?(_ notification: Notification) {
        guard let value = notification.userInfo?[Self.userInfoKey] as? String else { return nil }
        self.init(rawValue: value)
    }

    /// Posted in the app's process, where the coordinator listens.
    @MainActor
    func request() {
        NotificationCenter.default.post(
            name: .localMLXQuickActionRequested,
            object: nil,
            userInfo: [Self.userInfoKey: rawValue]
        )
    }
}

extension Notification.Name {
    nonisolated static let localMLXQuickActionRequested = Notification.Name("localMLX.quickActionRequested")
}

struct LocalMLXTalkIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Voice Conversation"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .foreground }

    func perform() async throws -> some IntentResult {
        await LocalMLXQuickAction.talk.request()
        return .result()
    }
}

struct LocalMLXWriteIntent: AppIntent {
    static let title: LocalizedStringResource = "New Chat"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .foreground }

    func perform() async throws -> some IntentResult {
        await LocalMLXQuickAction.write.request()
        return .result()
    }
}

struct LocalMLXSummarizeClipboardIntent: AppIntent {
    static let title: LocalizedStringResource = "Summarize Clipboard"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .foreground }

    func perform() async throws -> some IntentResult {
        await LocalMLXQuickAction.summarizeClipboard.request()
        return .result()
    }
}
