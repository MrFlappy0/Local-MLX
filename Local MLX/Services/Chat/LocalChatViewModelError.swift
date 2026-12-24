import Foundation

enum LocalChatViewModelError: LocalizedError, Sendable {
    case modelNotLoaded

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            String(localized: "Load a local model before starting a conversation.")
        }
    }
}
