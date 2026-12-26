import Foundation

nonisolated enum LocalMCPTransport: String, Codable, CaseIterable, Identifiable, Sendable {
    case stdio
    case httpLocalhost

    var id: String { rawValue }
}

nonisolated struct LocalMCPServerConfiguration: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var transport: LocalMCPTransport
    var commandOrURL: String
    var arguments: [String]
    var isEnabled: Bool
    /// Keeps access to the chosen folder between launches. Never exported.
    var folderBookmark: Data?

    init(
        id: UUID = UUID(),
        name: String,
        transport: LocalMCPTransport,
        commandOrURL: String,
        arguments: [String] = [],
        isEnabled: Bool = false,
        folderBookmark: Data? = nil
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.transport = transport
        self.commandOrURL = commandOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.arguments = arguments.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        self.isEnabled = isEnabled
        self.folderBookmark = folderBookmark
    }
}

nonisolated enum LocalMCPIntegrationCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case filesAndDocuments
    case development
    case productivity
    case research
    case data

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .filesAndDocuments: localizedString("Files & Documents")
        case .development: localizedString("Development")
        case .productivity: localizedString("Productivity")
        case .research: localizedString("Research")
        case .data: localizedString("Data")
        }
    }

    var symbolName: String {
        switch self {
        case .filesAndDocuments: "folder"
        case .development: "chevron.left.forwardslash.chevron.right"
        case .productivity: "checklist"
        case .research: "books.vertical"
        case .data: "tablecells"
        }
    }
}

nonisolated enum LocalModelToolCallingSupport: String, Equatable, Sendable {
    case supported
    case experimental
    case unsupported
    case unverified

    var displayTitle: String {
        switch self {
        case .supported: localizedString("Tool Calling Supported")
        case .experimental: localizedString("Experimental Tool Calling")
        case .unsupported: localizedString("Unsupported")
        case .unverified: localizedString("Not Yet Verified")
        }
    }

    static func classify(modelName: String) -> LocalModelToolCallingSupport {
        let lower = modelName.lowercased()
        if lower.contains("qwen1.5") || lower.contains("0.5b") || lower.contains("tinyllama") {
            return .unsupported
        }
        if lower.contains("qwen3-0.6b") || lower.contains("qwen3-1.7b") || lower.contains("gemma") || lower.contains("phi") {
            return .experimental
        }
        if lower.contains("qwen3")
            || lower.contains("qwen2.5")
            || lower.contains("llama-3.1")
            || lower.contains("llama-3.2")
            || lower.contains("llama-3.3")
            || lower.contains("mistral")
            || lower.contains("devstral")
            || lower.contains("command-r") {
            return .supported
        }
        return .unverified
    }
}
