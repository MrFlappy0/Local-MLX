import Foundation

/// The `localmlx://` links the app answers to. Anything can open a URL, so only these exact
/// forms are read: no query, no fragment and no extra path.
nonisolated enum LocalMLXDeepLink: Equatable, Sendable {
    case chat
    case newChat
    case models
    case documents
    case history
    case settings
    case conversation(UUID)

    private static let scheme = "localmlx"

    init?(url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == Self.scheme,
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil, parts.fragment == nil,
              let host = parts.host?.lowercased()
        else { return nil }

        if host == "conversation" {
            let path = parts.path.split(separator: "/", omittingEmptySubsequences: false)
            guard path.count == 2, path[0].isEmpty, let id = UUID(uuidString: String(path[1])) else { return nil }
            self = .conversation(id)
            return
        }

        guard parts.path.isEmpty || parts.path == "/" else { return nil }
        switch host {
        case "chat": self = .chat
        case "new-chat": self = .newChat
        case "models": self = .models
        case "documents": self = .documents
        case "history": self = .history
        case "settings": self = .settings
        default: return nil
        }
    }

    var url: URL? {
        let destination = switch self {
        case .chat: "chat"
        case .newChat: "new-chat"
        case .models: "models"
        case .documents: "documents"
        case .history: "history"
        case .settings: "settings"
        case .conversation(let id): "conversation/\(id.uuidString)"
        }
        return URL(string: "\(Self.scheme)://\(destination)")
    }
}
