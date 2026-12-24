import Foundation

enum LocalChatViewModelError: LocalizedError, Sendable {
    case modelNotLoaded

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            localizedString("Load a local model before starting a conversation.")
        }
    }
}
