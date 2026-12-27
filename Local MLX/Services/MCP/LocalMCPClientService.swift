import Foundation
import os

private nonisolated final class LoopbackNoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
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
    /// Saves the server and keeps the given variable values in the Keychain.
    /// A variable without a new value keeps the one it has.
    @discardableResult
    func saveServer(
        _ config: LocalMCPServerConfiguration,
        environmentValues: [String: String]
    ) async throws -> [LocalMCPServerConfiguration]
    /// The variables of a saved server that have a value. The values stay in the Keychain.
    func storedEnvironmentNames(for server: LocalMCPServerConfiguration) async -> Set<String>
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

/// For clients that keep no secrets, such as test doubles.
nonisolated extension LocalMCPServing {
    @discardableResult
    func saveServer(
        _ config: LocalMCPServerConfiguration,
        environmentValues: [String: String]
    ) async throws -> [LocalMCPServerConfiguration] {
        guard environmentValues.isEmpty else { throw LocalMCPError.secretStorageFailed }
        return try await saveServer(config)
    }

    func storedEnvironmentNames(for server: LocalMCPServerConfiguration) async -> Set<String> {
        []
    }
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
    private static let maximumToolPages = 5
    private static let mcpProtocolVersion = "2025-03-26"

    private let injectedFileURL: URL?
    private let secretStore: any LocalMCPSecretStoring
    private let fileManager = FileManager.default
    private let noRedirectDelegate = LoopbackNoRedirectDelegate()
    private let httpSession: URLSession
    private var httpSessionIDs: [UUID: String] = [:]
    private var initializedHTTPServers: Set<UUID> = []
    #if os(macOS) && LOCALMLX_COMMAND_SERVERS
    private var stdioSessions: [UUID: PersistentStdioMCPSession] = [:]
    #endif

    init(fileURL: URL? = nil, secretStore: any LocalMCPSecretStoring = LocalMCPKeychainSecretStore()) {
        self.injectedFileURL = fileURL?.standardizedFileURL
        self.secretStore = secretStore
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 130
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
            copy.folderBookmark = nil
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
            let environmentNames = server.transport == .stdio ? server.environmentNames : []
            try LocalMCPEnvironmentPolicy.validate(environmentNames)
            // A new identifier: an imported file can never reach the values of an existing server.
            imported.append(
                LocalMCPServerConfiguration(
                    id: UUID(),
                    name: server.name,
                    transport: server.transport,
                    commandOrURL: server.commandOrURL,
                    arguments: server.arguments,
                    isEnabled: false,
                    environmentNames: environmentNames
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
        try await saveServer(config, environmentValues: [:])
    }

    @discardableResult
    func saveServer(
        _ config: LocalMCPServerConfiguration,
        environmentValues: [String: String]
    ) async throws -> [LocalMCPServerConfiguration] {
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
        var config = config
        if config.transport != .stdio {
            config.environmentNames = []
        }
        try LocalMCPEnvironmentPolicy.validate(config.environmentNames)
        let current: [LocalMCPServerConfiguration]
        do {
            current = try loadServers()
        } catch {
            quarantineCorruptConfigIfPresent()
            current = []
        }
        let previousNames = current.first { $0.id == config.id }?.environmentNames ?? []
        var updated = current
        if let idx = updated.firstIndex(where: { $0.id == config.id }) {
            updated[idx] = config
        } else {
            updated.append(config)
        }
        for name in config.environmentNames {
            guard let value = environmentValues[name]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty
            else { continue }
            secretStore.setSecret(value, serverID: config.id, name: name)
            guard secretStore.secret(serverID: config.id, name: name) == value else {
                throw LocalMCPError.secretStorageFailed
            }
        }
        try persist(updated)
        removeSecrets(named: Set(previousNames).subtracting(config.environmentNames), serverID: config.id)
        httpSessionIDs.removeValue(forKey: config.id)
        initializedHTTPServers.remove(config.id)
        #if os(macOS) && LOCALMLX_COMMAND_SERVERS
        if let existingSession = stdioSessions.removeValue(forKey: config.id) {
            await existingSession.invalidate()
        }
        #endif
        return updated
    }

    @discardableResult
    func deleteServer(id: UUID) async throws -> [LocalMCPServerConfiguration] {
        var current = (try? loadServers()) ?? []
        let names = current.first { $0.id == id }?.environmentNames ?? []
        current.removeAll { $0.id == id }
        try persist(current)
        removeSecrets(named: Set(names), serverID: id)
        httpSessionIDs.removeValue(forKey: id)
        initializedHTTPServers.remove(id)
        #if os(macOS) && LOCALMLX_COMMAND_SERVERS
        if let existingSession = stdioSessions.removeValue(forKey: id) {
            await existingSession.invalidate()
        }
        #endif
        return current
    }

    func storedEnvironmentNames(for server: LocalMCPServerConfiguration) async -> Set<String> {
        Set(server.environmentNames.filter { secretStore.secret(serverID: server.id, name: $0) != nil })
    }

    private func removeSecrets(named names: Set<String>, serverID: UUID) {
        for name in names {
            secretStore.setSecret("", serverID: serverID, name: name)
        }
    }

    #if os(macOS) && LOCALMLX_COMMAND_SERVERS
    private func environmentValues(for server: LocalMCPServerConfiguration) throws -> [String: String] {
        try LocalMCPEnvironmentPolicy.validate(server.environmentNames)
        var values: [String: String] = [:]
        for name in server.environmentNames {
            guard let value = secretStore.secret(serverID: server.id, name: name) else {
                throw LocalMCPError.missingEnvironmentValue(name)
            }
            values[name] = value
        }
        return values
    }
    #endif

    private func quarantineCorruptConfigIfPresent() {
        guard let url = try? resolveFileURL(), fileManager.fileExists(atPath: url.path) else { return }
        let backupURL = url.deletingLastPathComponent()
            .appendingPathComponent("mcp-servers.corrupt-\(Int(Date.now.timeIntervalSince1970)).json")
        try? fileManager.moveItem(at: url, to: backupURL)
    }

    func discoverTools(for server: LocalMCPServerConfiguration) async throws -> [LocalMCPToolDescriptor] {
        var tools: [LocalMCPToolDescriptor] = []
        var cursor: String?
        // A server may split its list in pages; the bound stops one that never ends.
        for _ in 0..<Self.maximumToolPages {
            let params: [String: Any] = cursor.map { ["cursor": $0] } ?? [:]
            let responseData = try await sendRequest(method: "tools/list", params: params, to: server)
            tools += try LocalMCPJSONRPCCodec.parseToolsListResponse(
                data: responseData,
                serverID: server.id,
                serverName: server.name
            )
            cursor = LocalMCPJSONRPCCodec.nextCursor(in: responseData)
            if cursor == nil { break }
        }
        return tools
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
            #if os(macOS) && LOCALMLX_COMMAND_SERVERS
            let paramsData = try JSONSerialization.data(withJSONObject: params, options: [])
            let signature = [server.commandOrURL, server.arguments.joined(separator: "\u{0}"),
                             server.environmentNames.joined(separator: "\u{0}")].joined(separator: "|")
            let session: PersistentStdioMCPSession
            if let existing = stdioSessions[server.id], existing.signature == signature {
                session = existing
            } else {
                // Registered before suspending, so a second request cannot start another process.
                let environment = try environmentValues(for: server)
                let old = stdioSessions[server.id]
                session = PersistentStdioMCPSession(
                    command: server.commandOrURL,
                    arguments: server.arguments,
                    folderBookmark: server.folderBookmark,
                    environment: environment,
                    signature: signature
                )
                stdioSessions[server.id] = session
                await old?.invalidate()
            }
            do {
                return try await session.send(method: method, paramsData: paramsData)
            } catch {
                if stdioSessions[server.id] === session {
                    stdioSessions.removeValue(forKey: server.id)
                }
                await session.invalidate()
                throw error
            }
            #else
            throw LocalMCPError.commandServersUnavailable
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
        // A tool may work for a while; listing and initializing should not.
        let isToolCall = payload.range(of: Data("tools\\/call".utf8)) != nil
            || payload.range(of: Data("tools/call".utf8)) != nil
        request.timeoutInterval = isToolCall ? 120 : 30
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
    case executableNotFound(String)
    case nonLoopbackHostRejected
    case redirectRejected
    case responseTooLarge
    case serverDisabled
    case confirmationRequired
    case commandServersUnavailable
    case invalidResponse
    case httpStatus(Int)
    case serverError(String)
    case storageUnavailable
    case invalidEnvironmentNames
    case reservedEnvironmentName(String)
    case missingEnvironmentValue(String)
    case secretStorageFailed

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            localizedString("Provide a valid local MCP server name and command or localhost URL.")
        case .unsupportedExecutable:
            localizedString("Stdio MCP servers must use the approved npx or uvx executable. Use its absolute path if needed.")
        case .executableNotFound(let command):
            localizedString("\(command) was not found. Install Node.js for npx, or uv for uvx, then try again.")
        case .nonLoopbackHostRejected:
            localizedString("Local MCP HTTP servers must point strictly to localhost or 127.0.0.1.")
        case .redirectRejected:
            localizedString("Local MCP HTTP servers cannot redirect requests to another location.")
        case .responseTooLarge:
            localizedString("The local MCP server response exceeded the 2 MB safety limit.")
        case .serverDisabled:
            localizedString("Enable this local MCP server before invoking its tools.")
        case .confirmationRequired:
            localizedString("Explicit confirmation is required before running an MCP tool.")
        case .commandServersUnavailable:
            localizedString("This server starts a command, which this version of the app cannot do. Use a server listening on 127.0.0.1.")
        case .invalidResponse:
            localizedString("The local MCP server returned an invalid JSON-RPC payload.")
        case .httpStatus(let code):
            localizedString("The local MCP server returned HTTP status \(code).")
        case .serverError(let message):
            message
        case .storageUnavailable:
            localizedString("Local MCP configuration storage is unavailable.")
        case .invalidEnvironmentNames:
            localizedString("Use each variable name once, with only letters, digits and underscores, not starting with a digit.")
        case .reservedEnvironmentName(let name):
            localizedString("\(name) is reserved and cannot be set, because it can change how the server is started.")
        case .missingEnvironmentValue(let name):
            localizedString("Enter a value for \(name) in this server's settings.")
        case .secretStorageFailed:
            localizedString("The value could not be saved in the Keychain.")
        }
    }
}
