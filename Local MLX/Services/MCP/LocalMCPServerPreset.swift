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
    // New presets go at the end: the bridge port follows the order.
    case firecrawl
    case xcodeBuild
    case postgresReadOnly
    case duckDB
    case pandoc

    var id: String { rawValue }

    var category: LocalMCPIntegrationCategory {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase, .documentConverter, .pandoc: .filesAndDocuments
        case .gitReadOnly, .appleDocsLocal, .protocolTestServer, .libraryDocs, .chromeDevTools, .awsDocs,
             .xcodeBuild: .development
        case .sqliteLocal, .spreadsheets, .postgresReadOnly, .duckDB: .data
        case .wikipediaLocal, .fetchLocal, .webSearch, .webFetch, .browserAutomation,
             .arxivPapers, .wikipediaSearch, .braveSearch, .tavilySearch, .firecrawl: .research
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
        case .firecrawl: "flame"
        case .xcodeBuild: "wrench.and.screwdriver"
        case .postgresReadOnly: "server.rack"
        case .duckDB: "tablecells"
        case .pandoc: "arrow.left.arrow.right"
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
             .chromeDevTools, .awsDocs, .notion, .tavilySearch, .firecrawl: true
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
        case .firecrawl: "Firecrawl"
        case .xcodeBuild: "Xcode Builds (XcodeBuildMCP)"
        case .postgresReadOnly: "PostgreSQL (Read-Only)"
        case .duckDB: "DuckDB (Read-Only)"
        case .pandoc: "Document Conversion (Pandoc)"
        }
    }

    var summaryDescription: String {
        switch self {
        case .filesystemReadOnly:
            localizedString("Inspects and edits files in the Documents/LocalMLX folder.")
        case .markdownKnowledgeBase:
            localizedString("Reads and edits Markdown notes in the Documents/LocalMLX/Notes folder.")
        case .gitReadOnly:
            localizedString("Reads and changes a Git repository. Terminal asks for its folder.")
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
            localizedString("Reads, creates and edits Excel workbooks in the Documents/LocalMLX folder.")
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
        case .firecrawl:
            localizedString("Scrapes and crawls websites through Firecrawl, with your own API key.")
        case .xcodeBuild:
            localizedString("Builds, tests and runs Xcode projects.")
        case .postgresReadOnly:
            localizedString("Inspects and queries a PostgreSQL database without changing it.")
        case .duckDB:
            localizedString("Queries an existing DuckDB file, such as local.duckdb in Documents/LocalMLX.")
        case .pandoc:
            localizedString("Converts documents between Markdown, Word, HTML, PDF and more.")
        }
    }

    var permissionScope: String {
        switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase:
            localizedString("Limited to the chosen folder; write tools require explicit approval")
        case .gitReadOnly:
            localizedString("Runs locally; commits and resets require explicit approval")
        case .sqliteLocal:
            localizedString("Local data access; mutations require approval")
        case .appleDocsLocal:
            localizedString("Loopback 127.0.0.1:3001 only; redirects blocked")
        case .wikipediaLocal:
            localizedString("Loopback 127.0.0.1:3002 only; redirects blocked")
        case .fetchLocal:
            localizedString("Loopback 127.0.0.1 / localhost only; redirects blocked")
        case .postgresReadOnly:
            localizedString("Read-only database access")
        case .duckDB:
            localizedString("Read-only database access; queries can also read other files of your account")
        case .xcodeBuild:
            localizedString("Builds and launches apps, including the project's build scripts; changes require explicit approval")
        case .documentConverter:
            localizedString("Can read any file your account can read, and send requests to the internet")
        case .pandoc:
            localizedString("Can read and write any file of your account; converter filters can run code")
        case .browserAutomation, .chromeDevTools:
            localizedString("Controls a web browser and can run scripts in its pages")
        case .knowledgeMemory, .sequentialThinking, .timeZones, .protocolTestServer, .calculator, .spreadsheets:
            localizedString("Runs locally; changes require explicit approval")
        case .webSearch, .webFetch, .libraryDocs, .arxivPapers, .wikipediaSearch, .braveSearch,
             .awsDocs, .notion, .tavilySearch, .firecrawl:
            localizedString("Can send requests to the internet")
        }
    }

    var requirementsSummary: String {
        if isTemplateOnly {
            return localizedString("Template: requires a local Streamable HTTP MCP server on 127.0.0.1")
        }
        if self == .pandoc { return localizedString("Requires uv and pandoc on this Mac") }
        return defaultConfiguration.commandOrURL == "npx"
            ? localizedString("Requires Node.js and uv on this Mac")
            : localizedString("Requires uv on this Mac")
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

    /// A Mac can run any of them in Terminal; other devices only reach a server already running.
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
                name: "Filesystem",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-filesystem@2.6.0", documentsPath],
                isEnabled: false
            )
        case .markdownKnowledgeBase:
            return LocalMCPServerConfiguration(
                name: "Markdown Notes",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-filesystem@2.6.0", "\(documentsPath)/Notes"],
                isEnabled: false
            )
        case .gitReadOnly:
            return LocalMCPServerConfiguration(
                name: "Git Local",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-git@2026.12.25", "--repository", documentsPath],
                isEnabled: false
            )
        case .sqliteLocal:
            return LocalMCPServerConfiguration(
                name: "SQLite Local",
                transport: .stdio,
                commandOrURL: "uvx",
                // The server is archived and breaks with version 2 of the MCP library.
                arguments: ["--with", "mcp<2", "mcp-server-sqlite@2025.4.25", "--db-path", "\(documentsPath)/local.db"],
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
                arguments: ["-y", "@modelcontextprotocol/server-memory@2.2.4"],
                isEnabled: false
            )
        case .sequentialThinking:
            return LocalMCPServerConfiguration(
                name: "Sequential Thinking",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-sequential-thinking@2.2.2"],
                isEnabled: false
            )
        case .timeZones:
            return LocalMCPServerConfiguration(
                name: "Time",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-time@2026.12.25"],
                isEnabled: false
            )
        case .protocolTestServer:
            return LocalMCPServerConfiguration(
                name: "MCP Test Server",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@modelcontextprotocol/server-everything@2.5.1"],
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
                arguments: ["duckduckgo-mcp-server@0.8.0"],
                isEnabled: false
            )
        case .webFetch:
            return LocalMCPServerConfiguration(
                name: "Web Reader",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-fetch@2026.12.25"],
                isEnabled: false
            )
        case .libraryDocs:
            return LocalMCPServerConfiguration(
                name: "Context7 Docs",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@upstash/context7-mcp@4.9.21"],
                isEnabled: false
            )
        case .browserAutomation:
            return LocalMCPServerConfiguration(
                name: "Playwright Browser",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@playwright/mcp@0.0.88"],
                isEnabled: false
            )
        case .arxivPapers:
            return LocalMCPServerConfiguration(
                name: "arXiv",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["arxiv-mcp-server@0.8.5"],
                isEnabled: false
            )
        case .wikipediaSearch:
            return LocalMCPServerConfiguration(
                name: "Wikipedia",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["wikipedia-mcp@2.0.1"],
                isEnabled: false
            )
        case .calculator:
            return LocalMCPServerConfiguration(
                name: "Calculator",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-calculator@0.3.0"],
                isEnabled: false
            )
        case .spreadsheets:
            return LocalMCPServerConfiguration(
                name: "Excel",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["excel-mcp-server@2.6.6", "stdio", "--allow-dir", documentsPath],
                isEnabled: false
            )
        case .braveSearch:
            // Package and variable as documented by github.com/brave/brave-search-mcp-server.
            return LocalMCPServerConfiguration(
                name: "Brave Search",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@brave/brave-search-mcp-server@2.2.0"],
                isEnabled: false,
                environmentNames: ["BRAVE_API_KEY"]
            )
        case .chromeDevTools:
            return LocalMCPServerConfiguration(
                name: "Chrome DevTools",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "chrome-devtools-mcp@1.17.0"],
                isEnabled: false
            )
        case .awsDocs:
            return LocalMCPServerConfiguration(
                name: "AWS Docs",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["awslabs.aws-documentation-mcp-server@1.2.8"],
                isEnabled: false
            )
        case .notion:
            return LocalMCPServerConfiguration(
                name: "Notion",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "@notionhq/notion-mcp-server@2.7.0"],
                isEnabled: false,
                environmentNames: ["NOTION_TOKEN"]
            )
        case .tavilySearch:
            return LocalMCPServerConfiguration(
                name: "Tavily",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "tavily-mcp@0.2.22"],
                isEnabled: false,
                environmentNames: ["TAVILY_API_KEY"]
            )
        case .firecrawl:
            return LocalMCPServerConfiguration(
                name: "Firecrawl",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "firecrawl-mcp@3.47.0"],
                isEnabled: false,
                environmentNames: ["FIRECRAWL_API_KEY"]
            )
        case .xcodeBuild:
            return LocalMCPServerConfiguration(
                name: "XcodeBuildMCP",
                transport: .stdio,
                commandOrURL: "npx",
                arguments: ["-y", "xcodebuildmcp@2.7.0", "mcp"],
                isEnabled: false
            )
        case .postgresReadOnly:
            return LocalMCPServerConfiguration(
                name: "PostgreSQL",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["postgres-mcp@0.4.0", "--access-mode=restricted"],
                isEnabled: false,
                environmentNames: ["DATABASE_URI"]
            )
        case .duckDB:
            return LocalMCPServerConfiguration(
                name: "DuckDB",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-server-motherduck@1.1.1", "--db-path", "\(documentsPath)/local.duckdb"],
                isEnabled: false
            )
        case .pandoc:
            return LocalMCPServerConfiguration(
                name: "Pandoc",
                transport: .stdio,
                commandOrURL: "uvx",
                arguments: ["mcp-pandoc@0.11.1"],
                isEnabled: false
            )
        }
    }
}
