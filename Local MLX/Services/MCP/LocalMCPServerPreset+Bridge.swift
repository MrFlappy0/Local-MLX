import Foundation

/// Without command servers in the build, the user starts the server in Terminal behind
/// `mcp-proxy`, which only listens on 127.0.0.1, and the app connects to it over HTTP.
nonisolated extension LocalMCPServerPreset {
    var bridgePort: Int {
        3101 + (Self.allCases.firstIndex(of: self) ?? 0)
    }

    /// The configuration that adding the preset saves in this build.
    var connectionConfiguration: LocalMCPServerConfiguration {
        #if os(macOS) && LOCALMLX_COMMAND_SERVERS
        defaultConfiguration
        #else
        bridgeConfiguration
        #endif
    }

    var bridgeConfiguration: LocalMCPServerConfiguration {
        guard requiresMacOS else { return defaultConfiguration }
        return LocalMCPServerConfiguration(
            name: defaultConfiguration.name,
            transport: .httpLocalhost,
            commandOrURL: "http://127.0.0.1:\(bridgePort)/mcp",
            arguments: [],
            isEnabled: false
        )
    }

    /// The lines to run in Terminal before connecting; `nil` for the templates.
    /// Keys are typed at a prompt and inherited by the server, so they appear neither in the shell
    /// history nor in the process list, and the subshell forgets them when the server stops.
    var terminalCommand: String? {
        guard requiresMacOS else { return nil }
        let server = defaultConfiguration
        var lines = server.environmentNames.map { name in
            "printf '\(name): '; read -rs \(name); echo; export \(name)"
        }
        if self == .gitReadOnly {
            lines.append("printf 'Repository folder (full path): '; read -r REPOSITORY")
        }
        let documents = URL.documentsDirectory.path
        // A dedicated folder: the servers never get the whole of the user's Documents.
        let shared = "$HOME/Documents/LocalMLX"
        let arguments = server.arguments.map { argument in
            self == .gitReadOnly && argument == documents
                ? "$REPOSITORY"
                : argument.replacingOccurrences(of: documents, with: shared)
        }
        if arguments.contains(where: { $0.hasPrefix(shared) }) {
            lines.append("mkdir -p \"\(self == .markdownKnowledgeBase ? shared + "/Notes" : shared)\"")
        }
        let options = server.environmentNames.isEmpty ? [] : ["--pass-environment"]
        let command = ([server.commandOrURL] + arguments).map(Self.shellQuoted)
        lines.append((["uvx", "mcp-proxy@0.15.4", "--port", String(bridgePort)] + options + ["--"] + command)
            .joined(separator: " "))
        guard lines.count > 1 else { return lines[0] }
        return (["("] + lines.map { "  " + $0 } + [")"]).joined(separator: "\n")
    }

    /// Where the server's code and documentation are published.
    var sourceURL: URL? {
        let address: String? = switch self {
        case .filesystemReadOnly, .markdownKnowledgeBase, .knowledgeMemory, .sequentialThinking,
             .protocolTestServer:
            "https://github.com/modelcontextprotocol/servers"
        case .gitReadOnly: "https://github.com/modelcontextprotocol/servers/tree/main/src/git"
        case .timeZones: "https://github.com/modelcontextprotocol/servers/tree/main/src/time"
        case .webFetch: "https://github.com/modelcontextprotocol/servers/tree/main/src/fetch"
        case .sqliteLocal: "https://pypi.org/project/mcp-server-sqlite/"
        case .documentConverter: "https://github.com/microsoft/markitdown"
        case .webSearch: "https://github.com/nickclyde/duckduckgo-mcp-server"
        case .libraryDocs: "https://github.com/upstash/context7"
        case .browserAutomation: "https://github.com/microsoft/playwright-mcp"
        case .arxivPapers: "https://github.com/blazickjp/arxiv-mcp-server"
        case .wikipediaSearch: "https://github.com/rudra-ravi/wikipedia-mcp"
        case .calculator: "https://github.com/githejie/mcp-server-calculator"
        case .spreadsheets: "https://github.com/haris-musa/excel-mcp-server"
        case .braveSearch: "https://github.com/brave/brave-search-mcp-server"
        case .chromeDevTools: "https://github.com/ChromeDevTools/chrome-devtools-mcp"
        case .awsDocs: "https://github.com/awslabs/mcp"
        case .notion: "https://github.com/makenotion/notion-mcp-server"
        case .tavilySearch: "https://github.com/tavily-ai/tavily-mcp"
        case .firecrawl: "https://github.com/firecrawl/firecrawl-mcp-server"
        case .xcodeBuild: "https://github.com/getsentry/XcodeBuildMCP"
        case .postgresReadOnly: "https://pypi.org/project/postgres-mcp/"
        case .duckDB: "https://pypi.org/project/mcp-server-motherduck/"
        case .pandoc: "https://pypi.org/project/mcp-pandoc/"
        case .appleDocsLocal, .wikipediaLocal, .fetchLocal: nil
        }
        return address.flatMap(URL.init(string:))
    }

    private static func shellQuoted(_ argument: String) -> String {
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "@%+=:,./_-"))
        if argument.unicodeScalars.allSatisfy(plain.contains) { return argument }
        // Double quotes keep the two variables expanding.
        return argument.hasPrefix("$HOME") || argument == "$REPOSITORY" ? "\"\(argument)\"" : "'\(argument)'"
    }
}
