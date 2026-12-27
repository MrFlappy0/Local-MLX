import Foundation

nonisolated enum LocalMCPServerPreset: String, CaseIterable, Identifiable, Sendable {
    case filesystemReadOnly
    case markdownKnowledgeBase
    case gitReadOnly
    case sqliteLocal
    case appleDocsLocal
    case wikipediaLocal
    case fetchLocal
    case knowledgeMemory
    case sequentialThinking
    case timeZones
    case protocolTestServer
    case documentConverter
    case webSearch
    case webFetch
    case libraryDocs
    case browserAutomation
    case arxivPapers
    case wikipediaSearch
    case calculator
    case spreadsheets
    case braveSearch
    case chromeDevTools
    case awsDocs
    case notion
    case tavilySearch

    var id: String { rawValue }

    var category: LocalMCPIntegrationCategory {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase, .documentConverter: .filesAndDocuments
        case .gitReadOnly, .appleDocsLocal, .protocolTestServer, .libraryDocs, .chromeDevTools, .awsDocs: .development
        case .sqliteLocal, .spreadsheets: .data
        case .wikipediaLocal, .fetchLocal, .webSearch, .webFetch, .browserAutomation,
             .arxivPapers, .wikipediaSearch, .braveSearch, .tavilySearch: .research
        case .knowledgeMemory, .sequentialThinking, .timeZones, .calculator, .notion: .productivity
        }
    }

    var symbolName: String {
        switch self {
        case .filesystemReadOnly: "folder"
        case .markdownKnowledgeBase: "note.text"
        case .gitReadOnly: "arrow.triangle.branch"
        case .sqliteLocal: "cylinder.split.1x2"
        case .appleDocsLocal: "apple.logo"
        case .wikipediaLocal: "book"
        case .fetchLocal: "network"
        case .knowledgeMemory: "brain"
        case .sequentialThinking: "list.number"
        case .timeZones: "clock"
        case .protocolTestServer: "checkmark.seal"
        case .documentConverter: "doc.text"
        case .webSearch: "globe"
        case .webFetch: "safari"
        case .libraryDocs: "books.vertical"
        case .browserAutomation: "macwindow"
        case .arxivPapers: "graduationcap"
        case .wikipediaSearch: "character.book.closed"
        case .calculator: "function"
        case .spreadsheets: "tablecells.badge.ellipsis"
        case .braveSearch: "magnifyingglass"
        case .chromeDevTools: "hammer"
        case .awsDocs: "cloud"
        case .notion: "doc.richtext"
        case .tavilySearch: "sparkle.magnifyingglass"
        }
    }

    /// The preset a saved server came from, recognized by its name.
    static func matching(_ server: LocalMCPServerConfiguration) -> LocalMCPServerPreset? {
        // Servers added before the folder could be chosen kept their first name.
        if server.name == "Filesystem (Documents)" { return .filesystemReadOnly }
        return allCases.first { $0.defaultConfiguration.name.caseInsensitiveCompare(server.name) == .orderedSame }
    }

    var isTemplateOnly: Bool {
        switch self {
        case .appleDocsLocal, .wikipediaLocal, .fetchLocal: true
        default: false
        }
    }

    /// The server itself reaches the internet once it runs; shown before the user adds it.
    var usesInternet: Bool {
        switch self {
        case .documentConverter, .webSearch, .webFetch, .libraryDocs, .browserAutomation,
             .arxivPapers, .wikipediaSearch, .braveSearch,
             .chromeDevTools, .awsDocs, .notion, .tavilySearch: true
        default: false
        }
    }

    var displayTitle: String {
        switch self {
        case .filesystemReadOnly: "Filesystem"
        case .markdownKnowledgeBase: "Markdown Knowledge Base"
        case .gitReadOnly: "Git Repository (Local)"
        case .sqliteLocal: "SQLite Database (Local)"
        case .appleDocsLocal: "Apple Documentation Bridge"
        case .wikipediaLocal: "Wikipedia Reference Bridge"
        case .fetchLocal: "Local Streamable HTTP MCP"
        case .knowledgeMemory: "Knowledge Graph Memory"
        case .sequentialThinking: "Sequential Thinking"
        case .timeZones: "Time & Time Zones"
        case .protocolTestServer: "MCP Test Server"
        case .documentConverter: "Document to Markdown"
        case .webSearch: "Web Search (DuckDuckGo)"
        case .webFetch: "Web Page Reader"
        case .libraryDocs: "Library Documentation (Context7)"
        case .browserAutomation: "Browser Automation (Playwright)"
        case .arxivPapers: "arXiv Papers"
        case .wikipediaSearch: "Wikipedia"
        case .calculator: "Calculator"
        case .spreadsheets: "Excel Spreadsheets"
        case .braveSearch: "Brave Search"
        case .chromeDevTools: "Chrome DevTools"
        case .awsDocs: "AWS Documentation"
        case .notion: "Notion"
        case .tavilySearch: "Tavily Search"
        }
    }

    var summaryDescription: String {
        switch self {
        case .filesystemReadOnly:
            localizedString("Inspects files in a folder you choose, without external network access.")
        case .markdownKnowledgeBase:
            localizedString("Reads Markdown notes in a folder you choose.")
        case .gitReadOnly:
            localizedString("Reads and changes a Git repository. Choose its folder after adding the server.")
        case .sqliteLocal:
            localizedString("Queries a local SQLite database with schema inspection.")
        case .appleDocsLocal:
            localizedString("Connects to a local Apple documentation MCP bridge on 127.0.0.1:3001.")
        case .wikipediaLocal:
            localizedString("Connects to a local reference/Wikipedia MCP bridge on 127.0.0.1:3002.")
        case .fetchLocal:
            localizedString("Connects to a local Streamable HTTP / SSE MCP server on 127.0.0.1:3000.")
        case .knowledgeMemory:
            localizedString("Remembers people, projects and facts as a local knowledge graph.")
        case .sequentialThinking:
            localizedString("Helps the model work through a problem in numbered, revisable steps.")
        case .timeZones:
            localizedString("Gives the current time and converts between time zones.")
        case .protocolTestServer:
            localizedString("Official sample tools for checking that MCP works on this Mac.")
        case .documentConverter:
            localizedString("Converts PDF, Office and web documents to Markdown.")
        case .webSearch:
            localizedString("Lets the model search the web and read the results, without an API key.")
        case .webFetch:
            localizedString("Downloads a web page and turns it into readable text.")
        case .libraryDocs:
            localizedString("Looks up current documentation and examples for programming libraries.")
        case .browserAutomation:
            localizedString("Opens, reads and clicks through web pages in a real browser.")
        case .arxivPapers:
            localizedString("Searches research papers on arXiv and reads them.")
        case .wikipediaSearch:
            localizedString("Searches Wikipedia and reads articles in many languages.")
        case .calculator:
            localizedString("Computes exact results, so the model does not guess arithmetic.")
        case .spreadsheets:
            localizedString("Reads, creates and edits Excel workbooks in a folder you choose.")
        case .braveSearch:
            localizedString("Searches the web through the Brave Search API, with your own API key.")
        case .chromeDevTools:
            localizedString("Inspects and debugs pages in Google Chrome.")
        case .awsDocs:
            localizedString("Searches and reads the official AWS documentation.")
        case .notion:
            localizedString("Reads and edits your Notion pages, with your own integration token.")
        case .tavilySearch:
            localizedString("Searches the web through the Tavily API, with your own API key.")
        }
    }

    var permissionScope: String {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase:
            localizedString("Limited to the chosen folder; write tools require explicit approval")
        case .gitReadOnly:
            localizedString("Runs locally; commits and resets require explicit approval")
        case .sqliteLocal:
            localizedString("Local data access via uvx subprocess (macOS); mutations require approval")
        case .appleDocsLocal:
            localizedString("Loopback 127.0.0.1:3001 only; redirects blocked")
        case .wikipediaLocal:
            localizedString("Loopback 127.0.0.1:3002 only; redirects blocked")
        case .fetchLocal:
            localizedString("Loopback 127.0.0.1 / localhost only; redirects blocked")
        case .knowledgeMemory, .sequentialThinking, .timeZones, .protocolTestServer, .calculator, .spreadsheets:
            localizedString("Runs locally; changes require explicit approval")
        case .documentConverter, .webSearch, .webFetch, .libraryDocs, .browserAutomation,
             .arxivPapers, .wikipediaSearch, .braveSearch,
             .chromeDevTools, .awsDocs, .notion, .tavilySearch:
            localizedString("Can send requests to the internet")
        }
    }

    var requirementsSummary: String {
        if isTemplateOnly {
            return localizedString("Template: requires a local Streamable HTTP MCP server on 127.0.0.1")
        }
        return defaultConfiguration.commandOrURL == "npx"
            ? localizedString("Requires Node.js (npx) on macOS")
            : localizedString("Requires uv (uvx) on macOS")
    }

    /// Exactly what adding the preset will run or contact.
    var launchSummary: String {
        let configuration = defaultConfiguration
        let documents = URL.documentsDirectory.path
        return ([configuration.commandOrURL] + configuration.arguments)
            .map { $0.replacingOccurrences(of: documents, with: localizedString("App Documents")) }
            .joined(separator: " ")
    }

    var privacyNote: String {
        localizedString("Disabled by default. Tool outputs are treated as untrusted data, and side-effect calls always require your explicit approval.")
    }

    var platformBadge: String {
        requiresMacOS ? "macOS" : "macOS & iOS"
    }

    var requiresMacOS: Bool {
        defaultConfiguration.transport == .stdio
    }

    var isSupportedOnCurrentPlatform: Bool {
        #if os(macOS) && LOCALMLX_COMMAND_SERVERS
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
                name: "Filesystem",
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
                // The server is archived and breaks with version 2 of the MCP library.
                arguments: ["--with", "mcp<2", "mcp-server-sqlite", "--db-path", "\(documentsPath)/local.db"],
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
        case .knowledgeMemory:
            return LocalMCPServerConfiguration(
                name: "Knowledge Memory",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-memory"],
                isEnabled: false
            )
        case .sequentialThinking:
            return LocalMCPServerConfiguration(
                name: "Sequential Thinking",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-sequential-thinking"],
                isEnabled: false
            )
        case .timeZones:
            return LocalMCPServerConfiguration(
                name: "Time",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-time"],
                isEnabled: false
            )
        case .protocolTestServer:
            return LocalMCPServerConfiguration(
                name: "MCP Test Server",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-everything"],
                isEnabled: false
            )
        case .documentConverter:
            return LocalMCPServerConfiguration(
                name: "MarkItDown",
                transport: .stdio,
                commandOrURL: "uvx",
                // Pinned: the latest releases cannot be installed with Python 3.15.
                arguments: [
                    "--python", "3.14", "--with", "azure-ai-contentunderstanding>=1.2.0b3",
                    "markitdown-mcp==0.0.1a9",
                ],
                isEnabled: false
            )
        case .webSearch:
            return LocalMCPServerConfiguration(
                name: "Web Search",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["duckduckgo-mcp-server"],
                isEnabled: false
            )
        case .webFetch:
            return LocalMCPServerConfiguration(
                name: "Web Reader",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-fetch"],
                isEnabled: false
            )
        case .libraryDocs:
            return LocalMCPServerConfiguration(
                name: "Context7 Docs",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@upstash/context7-mcp"],
                isEnabled: false
            )
        case .browserAutomation:
            return LocalMCPServerConfiguration(
                name: "Playwright Browser",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@playwright/mcp@latest"],
                isEnabled: false
            )
        case .arxivPapers:
            return LocalMCPServerConfiguration(
                name: "arXiv",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["arxiv-mcp-server"],
                isEnabled: false
            )
        case .wikipediaSearch:
            return LocalMCPServerConfiguration(
                name: "Wikipedia",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["wikipedia-mcp"],
                isEnabled: false
            )
        case .calculator:
            return LocalMCPServerConfiguration(
                name: "Calculator",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-calculator"],
                isEnabled: false
            )
        case .spreadsheets:
            return LocalMCPServerConfiguration(
                name: "Excel",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["excel-mcp-server", "stdio", "--allow-dir", documentsPath],
                isEnabled: false
            )
        case .braveSearch:
            // Package and variable as documented by github.com/brave/brave-search-mcp-server.
            return LocalMCPServerConfiguration(
                name: "Brave Search",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@brave/brave-search-mcp-server"],
                isEnabled: false,
                environmentNames: ["BRAVE_API_KEY"]
            )
        case .chromeDevTools:
            return LocalMCPServerConfiguration(
                name: "Chrome DevTools",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "chrome-devtools-mcp@latest"],
                isEnabled: false
            )
        case .awsDocs:
            return LocalMCPServerConfiguration(
                name: "AWS Docs",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["awslabs.aws-documentation-mcp-server@latest"],
                isEnabled: false
            )
        case .notion:
            return LocalMCPServerConfiguration(
                name: "Notion",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@notionhq/notion-mcp-server"],
                isEnabled: false,
                environmentNames: ["NOTION_TOKEN"]
            )
        case .tavilySearch:
            return LocalMCPServerConfiguration(
                name: "Tavily",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "tavily-mcp"],
                isEnabled: false,
                environmentNames: ["TAVILY_API_KEY"]
            )
        }
    }
}
