import Foundation

nonisolated enum LocalMCPServerPreset: String, CaseIterable, Identifiable, Sendable {
    case filesystemReadOnly
    case markdownKnowledgeBase
    case gitReadOnly
    case sqliteLocal
    case csvDataLocal
    case appleDocsLocal
    case wikipediaLocal
    case fetchLocal

    var id: String { rawValue }

    var category: LocalMCPIntegrationCategory {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase: .filesAndDocuments
        case .gitReadOnly, .appleDocsLocal: .development
        case .sqliteLocal, .csvDataLocal: .data
        case .wikipediaLocal, .fetchLocal: .research
        }
    }

    var isTemplateOnly: Bool {
        switch self {
        case .appleDocsLocal, .wikipediaLocal, .fetchLocal: true
        case .filesystemReadOnly, .markdownKnowledgeBase, .gitReadOnly, .sqliteLocal, .csvDataLocal: false
        }
    }

    var displayTitle: String {
        switch self {
        case .filesystemReadOnly: "Filesystem (Documents)"
        case .markdownKnowledgeBase: "Markdown Knowledge Base"
        case .gitReadOnly: "Git Repository (Local)"
        case .sqliteLocal: "SQLite Database (Local)"
        case .csvDataLocal: "CSV & Structured Data"
        case .appleDocsLocal: "Apple Documentation Bridge"
        case .wikipediaLocal: "Wikipedia Reference Bridge"
        case .fetchLocal: "Local Streamable HTTP MCP"
        }
    }

    var summaryDescription: String {
        switch self {
        case .filesystemReadOnly:
            "Inspects files inside your Documents directory without external network access."
        case .markdownKnowledgeBase:
            "Reads local Markdown notes and knowledge vaults inside your Documents folder."
        case .gitReadOnly:
            "Reads Git status, diffs, commits, and branches for a local repository."
        case .sqliteLocal:
            "Queries a local SQLite database with schema inspection."
        case .csvDataLocal:
            "Inspects local CSV and JSON datasets via SQLite/DuckDB-compatible local MCP."
        case .appleDocsLocal:
            "Connects to a local Apple documentation MCP bridge on 127.0.0.1:3001."
        case .wikipediaLocal:
            "Connects to a local reference/Wikipedia MCP bridge on 127.0.0.1:3002."
        case .fetchLocal:
            "Connects to a local Streamable HTTP / SSE MCP server on 127.0.0.1:3000."
        }
    }

    var permissionScope: String {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase:
            "Scoped to Documents folder; write tools require explicit approval"
        case .gitReadOnly:
            "Local repository read/inspection via uvx subprocess (macOS)"
        case .sqliteLocal, .csvDataLocal:
            "Local data access via uvx subprocess (macOS); mutations require approval"
        case .appleDocsLocal:
            "Loopback 127.0.0.1:3001 only; redirects blocked"
        case .wikipediaLocal:
            "Loopback 127.0.0.1:3002 only; redirects blocked"
        case .fetchLocal:
            "Loopback 127.0.0.1 / localhost only; redirects blocked"
        }
    }

    var requirementsSummary: String {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase:
            "Requires Node.js (npx) on macOS"
        case .gitReadOnly, .sqliteLocal, .csvDataLocal:
            "Requires uv (uvx) on macOS"
        case .appleDocsLocal, .wikipediaLocal, .fetchLocal:
            "Template: requires a local Streamable HTTP MCP server on 127.0.0.1"
        }
    }

    var privacyNote: String {
        "Disabled by default. Tool outputs are treated as untrusted data, and side-effect calls always require your explicit approval."
    }

    var platformBadge: String {
        requiresMacOS ? "macOS" : "macOS & iOS"
    }

    var requiresMacOS: Bool {
        defaultConfiguration.transport == .stdio
    }

    var isSupportedOnCurrentPlatform: Bool {
        #if os(macOS)
        return true
        #else
        return !requiresMacOS
        #endif
    }

    var defaultConfiguration: LocalMCPServerConfiguration {
        let documentsPath = URL.documentsDirectory.path
        switch self {
        case .filesystemReadOnly:
            return LocalMCPServerConfiguration(
                name: "Filesystem (Documents)",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-filesystem", documentsPath],
                isEnabled: false
            )
        case .markdownKnowledgeBase:
            return LocalMCPServerConfiguration(
                name: "Markdown Notes",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-filesystem", "\(documentsPath)/Notes"],
                isEnabled: false
            )
        case .gitReadOnly:
            return LocalMCPServerConfiguration(
                name: "Git Local",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-git", "--repository", documentsPath],
                isEnabled: false
            )
        case .sqliteLocal:
            return LocalMCPServerConfiguration(
                name: "SQLite Local",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-sqlite", "--db-path", "\(documentsPath)/local.db"],
                isEnabled: false
            )
        case .csvDataLocal:
            return LocalMCPServerConfiguration(
                name: "CSV Data Local",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-sqlite", "--db-path", "\(documentsPath)/datasets.db"],
                isEnabled: false
            )
        case .appleDocsLocal:
            return LocalMCPServerConfiguration(
                name: "Apple Docs (Local)",
                transport: .httpLocalhost,
                commandOrURL: "http://127.0.0.1:3001/mcp",
                arguments: [],
                isEnabled: false
            )
        case .wikipediaLocal:
            return LocalMCPServerConfiguration(
                name: "Reference Bridge (Local)",
                transport: .httpLocalhost,
                commandOrURL: "http://127.0.0.1:3002/mcp",
                arguments: [],
                isEnabled: false
            )
        case .fetchLocal:
            return LocalMCPServerConfiguration(
                name: "Localhost MCP",
                transport: .httpLocalhost,
                commandOrURL: "http://127.0.0.1:3000/mcp",
                arguments: [],
                isEnabled: false
            )
        }
    }
}
