import Foundation
import os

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

    init(
        id: UUID = UUID(),
        name: String,
        transport: LocalMCPTransport,
        commandOrURL: String,
        arguments: [String] = [],
        isEnabled: Bool = false
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.transport = transport
        self.commandOrURL = commandOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.arguments = arguments.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        self.isEnabled = isEnabled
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
        case .filesAndDocuments: String(localized: "Files & Documents")
        case .development: String(localized: "Development")
        case .productivity: String(localized: "Productivity")
        case .research: String(localized: "Research")
        case .data: String(localized: "Data")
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
        case .supported: String(localized: "Tool Calling Supported")
        case .experimental: String(localized: "Experimental Tool Calling")
        case .unsupported: String(localized: "Unsupported")
        case .unverified: String(localized: "Not Yet Verified")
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

nonisolated struct LocalMCPToolDescriptor: Codable, Equatable, Identifiable, Sendable {
    var id: String { "\(serverID.uuidString)::\(name)" }
    let serverID: UUID
    let serverName: String
    let name: String
    let description: String
    let requiresExplicitConfirmation: Bool
    var inputSchemaSummary: String? = nil
}

nonisolated enum LocalMCPJSONRPCCodec {
    static func makeRequestData(
        id: Int,
        method: String,
        params: [String: Any] = [:]
    ) throws -> Data {
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [])
    }

    static func parseToolsListResponse(
        data: Data,
        serverID: UUID,
        serverName: String
    ) throws -> [LocalMCPToolDescriptor] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LocalMCPError.invalidResponse
        }
        if let errorObj = root["error"] as? [String: Any],
           let message = errorObj["message"] as? String {
            throw LocalMCPError.serverError(message)
        }
        guard let result = root["result"] as? [String: Any],
              let tools = result["tools"] as? [[String: Any]]
        else {
            return []
        }

        return tools.compactMap { item in
            guard let name = item["name"] as? String, !name.isEmpty else { return nil }
            let description = (item["description"] as? String) ?? ""
            var schemaSummary: String?
            if let schema = item["inputSchema"] as? [String: Any],
               let properties = schema["properties"] as? [String: Any],
               !properties.isEmpty {
                let requiredSet = Set((schema["required"] as? [String]) ?? [])
                let fields = properties.keys.sorted().prefix(8).map { key -> String in
                    let type = ((properties[key] as? [String: Any])?["type"] as? String) ?? "any"
                    return requiredSet.contains(key) ? "\(key):\(type)*" : "\(key)?:\(type)"
                }
                schemaSummary = "{\(fields.joined(separator: ", "))}"
            }
            return LocalMCPToolDescriptor(
                serverID: serverID,
                serverName: serverName,
                name: name,
                description: description,
                requiresExplicitConfirmation: true,
                inputSchemaSummary: schemaSummary
            )
        }
    }

    static func parseToolCallText(from data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LocalMCPError.invalidResponse
        }
        if let errorObj = root["error"] as? [String: Any],
           let message = errorObj["message"] as? String {
            throw LocalMCPError.serverError(message)
        }
        guard let result = root["result"] as? [String: Any] else {
            throw LocalMCPError.invalidResponse
        }
        if let content = result["content"] as? [[String: Any]] {
            let texts = content.compactMap { $0["text"] as? String }
            if !texts.isEmpty {
                return texts.joined(separator: "\n")
            }
        }
        if let serialized = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted]),
           let text = String(data: serialized, encoding: .utf8) {
            return text
        }
        return ""
    }

    static func isLoopbackURL(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host?.lowercased()
        else { return false }
        return host == "127.0.0.1" || host == "localhost" || host == "::1"
    }

    static func extractJSONRPCData(from data: Data, contentType: String?) -> Data {
        let lowerContentType = contentType?.lowercased() ?? ""
        let text = String(decoding: data, as: UTF8.self)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let looksLikeSSE = lowerContentType.contains("text/event-stream")
            || trimmed.hasPrefix("data:")
            || trimmed.hasPrefix("event:")
        guard looksLikeSSE else {
            return data
        }

        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let blocks = normalized.components(separatedBy: "\n\n")
        var candidates: [Data] = []
        for block in blocks {
            var dataLines: [String] = []
            for rawLine in block.components(separatedBy: "\n") where rawLine.hasPrefix("data:") {
                var value = String(rawLine.dropFirst(5))
                if value.hasPrefix(" ") {
                    value.removeFirst()
                }
                dataLines.append(value)
            }
            guard !dataLines.isEmpty else { continue }
            let joined = dataLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !joined.isEmpty, joined != "[DONE]" else { continue }
            let candidateData = Data(joined.utf8)
            if let obj = try? JSONSerialization.jsonObject(with: candidateData) as? [String: Any],
               obj["result"] != nil || obj["error"] != nil || obj["id"] != nil {
                candidates.append(candidateData)
            }
        }
        return candidates.last ?? data
    }
}

private final class LoopbackNoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Surface utilisée par l'interface et le chat. Permet de remplacer le client réel par un faux dans les tests.
nonisolated protocol LocalMCPServing: Sendable {
    func servers() async throws -> [LocalMCPServerConfiguration]
    @discardableResult
    func saveServer(_ config: LocalMCPServerConfiguration) async throws -> [LocalMCPServerConfiguration]
    @discardableResult
    func deleteServer(id: UUID) async throws -> [LocalMCPServerConfiguration]
    func discoverTools(for server: LocalMCPServerConfiguration) async throws -> [LocalMCPToolDescriptor]
    func callTool(
        name: String,
        arguments: sending [String: Any],
        on server: LocalMCPServerConfiguration,
        userApproved: Bool
    ) async throws -> String
}

actor LocalMCPClientService: LocalMCPServing {
    static let shared = LocalMCPClientService()

    private nonisolated struct StorageDocument: Codable, Sendable {
        let schemaVersion: Int
        let servers: [LocalMCPServerConfiguration]
    }

    private static let schemaVersion = 1
    private static let fileName = "mcp-servers.json"
    private static let maxResponseBytes = 2_097_152
    private static let mcpProtocolVersion = "2025-03-26"

    private let injectedFileURL: URL?
    private let fileManager = FileManager.default
    private let noRedirectDelegate = LoopbackNoRedirectDelegate()
    private let httpSession: URLSession
    private var httpSessionIDs: [UUID: String] = [:]
    private var initializedHTTPServers: Set<UUID> = []
    #if os(macOS)
    private var stdioSessions: [UUID: PersistentStdioMCPSession] = [:]
    #endif

    init(fileURL: URL? = nil) {
        self.injectedFileURL = fileURL?.standardizedFileURL
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        self.httpSession = URLSession(configuration: configuration, delegate: noRedirectDelegate, delegateQueue: nil)
    }

    func servers() async throws -> [LocalMCPServerConfiguration] {
        try loadServers()
    }

    private func loadServers() throws -> [LocalMCPServerConfiguration] {
        let url = try resolveFileURL()
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(StorageDocument.self, from: data)
        return decoded.servers
    }

    nonisolated static func exportConfigurationsJSON(
        _ servers: [LocalMCPServerConfiguration],
        redactSensitiveArguments shouldRedactSensitiveArguments: Bool = true
    ) throws -> Data {
        let sanitized = servers.map { server -> LocalMCPServerConfiguration in
            var copy = server
            if shouldRedactSensitiveArguments {
                if copy.transport == .httpLocalhost {
                    copy.commandOrURL = displayTarget(for: copy)
                }
                copy.arguments = redactSensitiveArguments(server.arguments)
            }
            copy.isEnabled = false
            return copy
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(StorageDocument(schemaVersion: schemaVersion, servers: sanitized))
    }

    nonisolated static func importConfigurationsJSON(_ data: Data) throws -> [LocalMCPServerConfiguration] {
        let decoded = try JSONDecoder().decode(StorageDocument.self, from: data)
        var imported: [LocalMCPServerConfiguration] = []
        imported.reserveCapacity(decoded.servers.count)
        for server in decoded.servers {
            guard !server.name.isEmpty, !server.commandOrURL.isEmpty else {
                throw LocalMCPError.invalidConfiguration
            }
            if server.transport == .httpLocalhost,
               !LocalMCPJSONRPCCodec.isLoopbackURL(server.commandOrURL) {
                throw LocalMCPError.nonLoopbackHostRejected
            }
            if server.transport == .stdio,
               !LocalMCPCommandPolicy.accepts(command: server.commandOrURL) {
                throw LocalMCPError.unsupportedExecutable
            }
            imported.append(
                LocalMCPServerConfiguration(
                    id: UUID(),
                    name: server.name,
                    transport: server.transport,
                    commandOrURL: server.commandOrURL,
                    arguments: server.arguments,
                    isEnabled: false
                )
            )
        }
        return imported
    }

    nonisolated static func displayTarget(for server: LocalMCPServerConfiguration) -> String {
        switch server.transport {
        case .stdio:
            return ([server.commandOrURL] + redactSensitiveArguments(server.arguments))
                .joined(separator: " ")
        case .httpLocalhost:
            guard var components = URLComponents(string: server.commandOrURL) else {
                return server.commandOrURL
            }
            components.user = nil
            components.password = nil
            components.queryItems = components.queryItems?.map { item in
                let key = item.name.lowercased()
                let isSensitive = ["token", "key", "secret", "password", "passwd", "auth"]
                    .contains(where: key.contains)
                return isSensitive ? URLQueryItem(name: item.name, value: "<REDACTED>") : item
            }
            return components.string ?? server.commandOrURL
        }
    }

    nonisolated static func redactSensitiveArguments(_ arguments: [String]) -> [String] {
        let sensitiveFlags = ["--token", "--api-key", "--apikey", "--secret", "--password", "--auth", "-t"]
        var result: [String] = []
        var redactNext = false
        for arg in arguments {
            if redactNext {
                result.append("<REDACTED>")
                redactNext = false
                continue
            }
            let lower = arg.lowercased()
            if sensitiveFlags.contains(lower) {
                result.append(arg)
                redactNext = true
            } else if lower.contains("token=")
                || lower.contains("key=")
                || lower.contains("secret=")
                || lower.contains("password=")
                || lower.contains("passwd=")
                || lower.contains("auth=")
                || lower.contains("bearer ") {
                if let eq = arg.firstIndex(of: "=") {
                    result.append(String(arg[...eq]) + "<REDACTED>")
                } else {
                    result.append("<REDACTED>")
                }
            } else {
                result.append(arg)
            }
        }
        return result
    }

    @discardableResult
    func saveServer(_ config: LocalMCPServerConfiguration) async throws -> [LocalMCPServerConfiguration] {
        guard !config.name.isEmpty, !config.commandOrURL.isEmpty else {
            throw LocalMCPError.invalidConfiguration
        }
        if config.transport == .httpLocalhost,
           !LocalMCPJSONRPCCodec.isLoopbackURL(config.commandOrURL) {
            throw LocalMCPError.nonLoopbackHostRejected
        }
        if config.transport == .stdio,
           !LocalMCPCommandPolicy.accepts(command: config.commandOrURL) {
            throw LocalMCPError.unsupportedExecutable
        }
        let current: [LocalMCPServerConfiguration]
        do {
            current = try loadServers()
        } catch {
            quarantineCorruptConfigIfPresent()
            current = []
        }
        var updated = current
        if let idx = updated.firstIndex(where: { $0.id == config.id }) {
            updated[idx] = config
        } else {
            updated.append(config)
        }
        try persist(updated)
        httpSessionIDs.removeValue(forKey: config.id)
        initializedHTTPServers.remove(config.id)
        #if os(macOS)
        if let existingSession = stdioSessions.removeValue(forKey: config.id) {
            await existingSession.invalidate()
        }
        #endif
        return updated
    }

    @discardableResult
    func deleteServer(id: UUID) async throws -> [LocalMCPServerConfiguration] {
        var current = (try? loadServers()) ?? []
        current.removeAll { $0.id == id }
        try persist(current)
        httpSessionIDs.removeValue(forKey: id)
        initializedHTTPServers.remove(id)
        #if os(macOS)
        if let existingSession = stdioSessions.removeValue(forKey: id) {
            await existingSession.invalidate()
        }
        #endif
        return current
    }

    private func quarantineCorruptConfigIfPresent() {
        guard let url = try? resolveFileURL(), fileManager.fileExists(atPath: url.path) else { return }
        let backupURL = url.deletingLastPathComponent()
            .appendingPathComponent("mcp-servers.corrupt-\(Int(Date.now.timeIntervalSince1970)).json")
        try? fileManager.moveItem(at: url, to: backupURL)
    }

    func discoverTools(for server: LocalMCPServerConfiguration) async throws -> [LocalMCPToolDescriptor] {
        let responseData = try await sendRequest(method: "tools/list", params: [:], to: server)
        return try LocalMCPJSONRPCCodec.parseToolsListResponse(
            data: responseData,
            serverID: server.id,
            serverName: server.name
        )
    }

    func callTool(
        name: String,
        arguments: sending [String: Any],
        on server: LocalMCPServerConfiguration,
        userApproved: Bool
    ) async throws -> String {
        guard server.isEnabled else {
            throw LocalMCPError.serverDisabled
        }
        guard userApproved else {
            throw LocalMCPError.confirmationRequired
        }
        let responseData = try await sendRequest(
            method: "tools/call",
            params: ["name": name, "arguments": arguments],
            to: server
        )
        return try LocalMCPJSONRPCCodec.parseToolCallText(from: responseData)
    }

    private func sendRequest(
        method: String,
        params: [String: Any],
        to server: LocalMCPServerConfiguration
    ) async throws -> Data {
        switch server.transport {
        case .httpLocalhost:
            try await ensureHTTPInitialized(for: server)
            let reqData = try LocalMCPJSONRPCCodec.makeRequestData(id: 2, method: method, params: params)
            do {
                return try await sendRawHTTPJSONRPC(reqData, to: server)
            } catch LocalMCPError.httpStatus(404) {
                httpSessionIDs.removeValue(forKey: server.id)
                initializedHTTPServers.remove(server.id)
                try await ensureHTTPInitialized(for: server)
                return try await sendRawHTTPJSONRPC(reqData, to: server)
            }

        case .stdio:
            #if os(macOS)
            let paramsData = try JSONSerialization.data(withJSONObject: params, options: [])
            let signature = "\(server.commandOrURL)|\(server.arguments.joined(separator: "\u{0}"))"
            let session: PersistentStdioMCPSession
            if let existing = stdioSessions[server.id],
               await existing.matches(signature: signature) {
                session = existing
            } else {
                if let old = stdioSessions.removeValue(forKey: server.id) {
                    await old.invalidate()
                }
                let created = PersistentStdioMCPSession(
                    command: server.commandOrURL,
                    arguments: server.arguments,
                    signature: signature
                )
                stdioSessions[server.id] = created
                session = created
            }
            do {
                return try await session.send(method: method, paramsData: paramsData)
            } catch {
                stdioSessions.removeValue(forKey: server.id)
                await session.invalidate()
                throw error
            }
            #else
            throw LocalMCPError.stdioUnavailableOnMobile
            #endif
        }
    }

    private func ensureHTTPInitialized(for server: LocalMCPServerConfiguration) async throws {
        guard !initializedHTTPServers.contains(server.id) else { return }
        let initReq = try LocalMCPJSONRPCCodec.makeRequestData(
            id: 1,
            method: "initialize",
            params: [
                "protocolVersion": Self.mcpProtocolVersion,
                "capabilities": [:],
                "clientInfo": ["name": "Local MLX", "version": "1.0"]
            ]
        )
        _ = try await sendRawHTTPJSONRPC(initReq, to: server)
        initializedHTTPServers.insert(server.id)
        if let initializedNote = try? JSONSerialization.data(
            withJSONObject: ["jsonrpc": "2.0", "method": "notifications/initialized"],
            options: []
        ) {
            _ = try? await sendRawHTTPJSONRPC(initializedNote, to: server, allowEmptyResponse: true)
        }
    }

    private func sendRawHTTPJSONRPC(
        _ payload: Data,
        to server: LocalMCPServerConfiguration,
        allowEmptyResponse: Bool = false
    ) async throws -> Data {
        guard LocalMCPJSONRPCCodec.isLoopbackURL(server.commandOrURL),
              let url = URL(string: server.commandOrURL)
        else {
            throw LocalMCPError.nonLoopbackHostRejected
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(Self.mcpProtocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
        if let sessionID = httpSessionIDs[server.id] {
            request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id")
        }
        request.httpBody = payload

        let (data, response) = try await httpSession.data(for: request)
        if let http = response as? HTTPURLResponse {
            if (300...399).contains(http.statusCode) {
                throw LocalMCPError.redirectRejected
            }
            if !(200...299).contains(http.statusCode) {
                throw LocalMCPError.httpStatus(http.statusCode)
            }
            if let sessionID = http.value(forHTTPHeaderField: "Mcp-Session-Id"),
               !sessionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                httpSessionIDs[server.id] = sessionID.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard data.count <= Self.maxResponseBytes else {
                throw LocalMCPError.responseTooLarge
            }
            if allowEmptyResponse && data.isEmpty {
                return data
            }
            let contentType = http.value(forHTTPHeaderField: "Content-Type")
            return LocalMCPJSONRPCCodec.extractJSONRPCData(from: data, contentType: contentType)
        }
        guard data.count <= Self.maxResponseBytes else {
            throw LocalMCPError.responseTooLarge
        }
        return LocalMCPJSONRPCCodec.extractJSONRPCData(from: data, contentType: nil)
    }

    private func persist(_ servers: [LocalMCPServerConfiguration]) throws {
        let url = try resolveFileURL()
        let dir = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: dir.path) {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let doc = StorageDocument(schemaVersion: Self.schemaVersion, servers: servers)
        let data = try JSONEncoder().encode(doc)
        try data.write(to: url, options: .atomic)
    }

    private func resolveFileURL() throws -> URL {
        if let injectedFileURL {
            return injectedFileURL
        }
        guard let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw LocalMCPError.storageUnavailable
        }
        return base
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent(Self.fileName, isDirectory: false)
    }
}

nonisolated enum LocalMCPError: LocalizedError, Equatable, Sendable {
    case invalidConfiguration
    case unsupportedExecutable
    case nonLoopbackHostRejected
    case redirectRejected
    case responseTooLarge
    case serverDisabled
    case confirmationRequired
    case stdioUnavailableOnMobile
    case invalidResponse
    case httpStatus(Int)
    case serverError(String)
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            String(localized: "Provide a valid local MCP server name and command or localhost URL.")
        case .unsupportedExecutable:
            String(localized: "Stdio MCP servers must use the approved npx or uvx executable. Use its absolute path if needed.")
        case .nonLoopbackHostRejected:
            String(localized: "Local MCP HTTP servers must point strictly to localhost or 127.0.0.1.")
        case .redirectRejected:
            String(localized: "Local MCP HTTP servers cannot redirect requests to another location.")
        case .responseTooLarge:
            String(localized: "The local MCP server response exceeded the 2 MB safety limit.")
        case .serverDisabled:
            String(localized: "Enable this local MCP server before invoking its tools.")
        case .confirmationRequired:
            String(localized: "Explicit confirmation is required before running an MCP tool.")
        case .stdioUnavailableOnMobile:
            String(localized: "Stdio MCP subprocesses are available only on macOS. Use localhost HTTP on iOS.")
        case .invalidResponse:
            String(localized: "The local MCP server returned an invalid JSON-RPC payload.")
        case .httpStatus(let code):
            String(localized: "The local MCP server returned HTTP status \(code).")
        case .serverError(let message):
            message
        case .storageUnavailable:
            String(localized: "Local MCP configuration storage is unavailable.")
        }
    }
}

#if os(macOS)
private actor PersistentStdioMCPSession {
    private static let maxLineBufferBytes = 2_097_152
    private static let maxStderrBytes = 16_384

    private let command: String
    private let arguments: [String]
    private let signature: String

    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var stderrHandle: FileHandle?
    private var stdoutContinuation: AsyncStream<Data>.Continuation?
    private var stdoutReaderTask: Task<Void, Never>?
    private var initializeTask: Task<Void, Error>?
    private var lineBuffer = Data()
    private var stderrBuffer = Data()
    private var nextID = 1
    private var isInitialized = false
    private var pending: [Int: CheckedContinuation<Data, Error>] = [:]

    init(command: String, arguments: [String], signature: String) {
        self.command = command
        self.arguments = arguments
        self.signature = signature
    }

    func matches(signature other: String) -> Bool {
        signature == other && (process?.isRunning ?? true)
    }

    func invalidate(with error: Error? = nil) {
        initializeTask?.cancel()
        initializeTask = nil
        stdoutReaderTask?.cancel()
        stdoutReaderTask = nil
        stdoutContinuation?.finish()
        stdoutContinuation = nil
        stdoutHandle?.readabilityHandler = nil
        stderrHandle?.readabilityHandler = nil
        try? stdinHandle?.close()
        try? stdoutHandle?.close()
        try? stderrHandle?.close()
        if let proc = process, proc.isRunning {
            let pid = proc.processIdentifier
            proc.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.3) {
                if proc.isRunning {
                    kill(pid, SIGKILL)
                }
            }
        }
        process = nil
        stdinHandle = nil
        stdoutHandle = nil
        stderrHandle = nil
        isInitialized = false
        let finalError = error ?? LocalMCPError.serverError(stderrContextMessage(fallback: "MCP session closed"))
        let waiters = pending
        pending.removeAll()
        for (_, cont) in waiters {
            cont.resume(throwing: finalError)
        }
    }

    func send(method: String, paramsData: Data) async throws -> Data {
        try await ensureInitialized()
        let requestID = nextID
        nextID += 1
        let paramsObj = (try? JSONSerialization.jsonObject(with: paramsData) as? [String: Any]) ?? [:]
        let payload = try LocalMCPJSONRPCCodec.makeRequestData(id: requestID, method: method, params: paramsObj)
        return try await writeAndWait(id: requestID, payload: payload)
    }

    private func ensureInitialized() async throws {
        if process == nil || !(process?.isRunning ?? false) {
            try startProcess()
        }
        if isInitialized { return }
        if let existingInit = initializeTask {
            return try await existingInit.value
        }

        let task = Task<Void, Error> {
            let initID = nextID
            nextID += 1
            let initReq = try LocalMCPJSONRPCCodec.makeRequestData(
                id: initID,
                method: "initialize",
                params: [
                    "protocolVersion": "2025-03-26",
                    "capabilities": [:],
                    "clientInfo": ["name": "Local MLX", "version": "1.0"]
                ]
            )
            _ = try await writeAndWait(id: initID, payload: initReq)
            let initializedNote = try JSONSerialization.data(
                withJSONObject: ["jsonrpc": "2.0", "method": "notifications/initialized"],
                options: []
            )
            try writeLine(initializedNote)
            isInitialized = true
        }
        initializeTask = task
        defer { initializeTask = nil }
        try await task.value
    }

    private func startProcess() throws {
        guard let executableURL = LocalMCPCommandPolicy.resolve(
            command: command,
            searchPath: ProcessInfo.processInfo.environment["PATH"]
        ) else {
            throw LocalMCPError.unsupportedExecutable
        }
        let proc = Process()
        proc.executableURL = executableURL
        proc.arguments = arguments

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        let procID = ObjectIdentifier(proc)
        proc.terminationHandler = { [weak self] _ in
            Task { await self?.handleTermination(processID: procID) }
        }
        try proc.run()

        _ = fcntl(inPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        let (stdoutStream, continuation) = AsyncStream<Data>.makeStream()
        stdoutContinuation = continuation
        stdoutReaderTask = Task { [weak self] in
            for await chunk in stdoutStream {
                await self?.consumeStdoutChunk(chunk)
            }
        }

        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                continuation.finish()
                return
            }
            continuation.yield(chunk)
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            Task { await self?.consumeStderrChunk(chunk) }
        }

        process = proc
        stdinHandle = inPipe.fileHandleForWriting
        stdoutHandle = outPipe.fileHandleForReading
        stderrHandle = errPipe.fileHandleForReading
        isInitialized = false
        lineBuffer.removeAll(keepingCapacity: true)
        stderrBuffer.removeAll(keepingCapacity: true)
    }

    private func writeLine(_ data: Data) throws {
        guard let stdinHandle else { throw LocalMCPError.serverError("MCP stdin unavailable") }
        var line = data
        line.append(0x0A)
        try stdinHandle.write(contentsOf: line)
    }

    private func writeAndWait(id: Int, payload: Data) async throws -> Data {
        try Task.checkCancellation()
        try writeLine(payload)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                pending[id] = continuation
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(8))
                    await self?.timeoutRequest(id: id)
                }
            }
        } onCancel: {
            Task { await self.cancelRequest(id: id) }
        }
    }

    private func consumeStdoutChunk(_ chunk: Data) {
        lineBuffer.append(chunk)
        if lineBuffer.count > Self.maxLineBufferBytes {
            lineBuffer.removeAll(keepingCapacity: false)
            invalidate(with: LocalMCPError.responseTooLarge)
            return
        }
        while let newlineIndex = lineBuffer.firstIndex(of: 0x0A) {
            let line = Data(lineBuffer[..<newlineIndex])
            lineBuffer.removeSubrange(...newlineIndex)
            guard !line.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let id = obj["id"] as? Int,
                  let cont = pending.removeValue(forKey: id)
            else { continue }
            cont.resume(returning: line)
        }
    }

    private func consumeStderrChunk(_ chunk: Data) {
        stderrBuffer.append(chunk)
        if stderrBuffer.count > Self.maxStderrBytes {
            stderrBuffer.removeFirst(stderrBuffer.count - Self.maxStderrBytes)
        }
    }

    private func cancelRequest(id: Int) {
        guard let cont = pending.removeValue(forKey: id) else { return }
        cont.resume(throwing: CancellationError())
    }

    private func timeoutRequest(id: Int) {
        guard pending[id] != nil else { return }
        invalidate(with: LocalMCPError.serverError(stderrContextMessage(fallback: "MCP request timed out")))
    }

    private func stderrContextMessage(fallback: String) -> String {
        let stderrText = String(decoding: stderrBuffer, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stderrText.isEmpty else { return fallback }
        return "\(fallback): \(stderrText)"
    }

    private func handleTermination(processID: ObjectIdentifier) {
        guard let process, ObjectIdentifier(process) == processID else { return }
        invalidate()
    }
}
#endif
