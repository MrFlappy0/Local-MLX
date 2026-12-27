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
    /// Names of the environment variables given to a stdio server. Their values stay in the Keychain.
    var environmentNames: [String]

    init(
        id: UUID = UUID(),
        name: String,
        transport: LocalMCPTransport,
        commandOrURL: String,
        arguments: [String] = [],
        isEnabled: Bool = false,
        folderBookmark: Data? = nil,
        environmentNames: [String] = []
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.transport = transport
        self.commandOrURL = commandOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.arguments = arguments.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        self.isEnabled = isEnabled
        self.folderBookmark = folderBookmark
        self.environmentNames = environmentNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// `env` is how other apps write variables. Only its names are read, never its values.
    private nonisolated enum ImportKeys: String, CodingKey {
        case env
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        transport = try values.decode(LocalMCPTransport.self, forKey: .transport)
        commandOrURL = try values.decode(String.self, forKey: .commandOrURL)
        arguments = try values.decode([String].self, forKey: .arguments)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        folderBookmark = try values.decodeIfPresent(Data.self, forKey: .folderBookmark)
        let declared = try values.decodeIfPresent([String].self, forKey: .environmentNames) ?? []
        let imported = try decoder.container(keyedBy: ImportKeys.self)
            .decodeIfPresent([String: String].self, forKey: .env) ?? [:]
        environmentNames = declared + imported.keys.filter { !declared.contains($0) }.sorted()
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
        if lower.contains("qwen3-0.6b") || lower.contains("qwen3-1.7b") || lower.contains("qwen3.5-0.8b")
            || lower.contains("qwen3.5-2b") || lower.contains("lfm2") || lower.contains("gemma") || lower.contains("phi") {
            return .experimental
        }
        if lower.contains("qwen3")
            || lower.contains("qwen2.5")
            || lower.contains("llama-3.1")
            || lower.contains("llama-3.2")
            || lower.contains("llama-3.3")
            || lower.contains("mistral")
            || lower.contains("devstral")
            || lower.contains("ministral")
            || lower.contains("gpt-oss")
            || lower.contains("command-r") {
            return .supported
        }
        return .unverified
    }
}
