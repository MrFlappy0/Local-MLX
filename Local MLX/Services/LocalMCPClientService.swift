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

nonisolated struct LocalMCPToolDescriptor: Codable, Equatable, Identifiable, Sendable {
    var id: String { "\(serverID.uuidString)::\(name)" }
    let serverID: UUID
    let serverName: String
    let name: String
    let description: String
    let requiresExplicitConfirmation: Bool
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
            let lower = name.lowercased()
            let isReadOnlyHint = ((item["annotations"] as? [String: Any])?["readOnlyHint"] as? Bool) == true
            let sideEffectKeywords = ["write", "delete", "remove", "exec", "run", "shell", "create", "post", "put", "update"]
            let needsConfirm = !isReadOnlyHint || sideEffectKeywords.contains(where: lower.contains)
            return LocalMCPToolDescriptor(
                serverID: serverID,
                serverName: serverName,
                name: name,
                description: description,
                requiresExplicitConfirmation: needsConfirm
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
}

actor LocalMCPClientService {
    static let shared = LocalMCPClientService()

    private struct StorageDocument: Codable {
        let schemaVersion: Int
        let servers: [LocalMCPServerConfiguration]
    }

    private static let schemaVersion = 1
    private static let fileName = "mcp-servers.json"

    private let injectedFileURL: URL?
    private let fileManager = FileManager.default

    init(fileURL: URL? = nil) {
        self.injectedFileURL = fileURL?.standardizedFileURL
    }

    func servers() throws -> [LocalMCPServerConfiguration] {
        let url = try resolveFileURL()
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(StorageDocument.self, from: data)
        return decoded.servers
    }

    @discardableResult
    func saveServer(_ config: LocalMCPServerConfiguration) throws -> [LocalMCPServerConfiguration] {
        guard !config.name.isEmpty, !config.commandOrURL.isEmpty else {
            throw LocalMCPError.invalidConfiguration
        }
        if config.transport == .httpLocalhost,
           !LocalMCPJSONRPCCodec.isLoopbackURL(config.commandOrURL) {
            throw LocalMCPError.nonLoopbackHostRejected
        }
        var current = (try? servers()) ?? []
        if let idx = current.firstIndex(where: { $0.id == config.id }) {
            current[idx] = config
        } else {
            current.append(config)
        }
        try persist(current)
        return current
    }

    @discardableResult
    func deleteServer(id: UUID) throws -> [LocalMCPServerConfiguration] {
        var current = (try? servers()) ?? []
        current.removeAll { $0.id == id }
        try persist(current)
        return current
    }

    func discoverTools(for server: LocalMCPServerConfiguration) async throws -> [LocalMCPToolDescriptor] {
        let reqData = try LocalMCPJSONRPCCodec.makeRequestData(id: 1, method: "tools/list")
        let responseData = try await sendRawJSONRPC(reqData, to: server)
        return try LocalMCPJSONRPCCodec.parseToolsListResponse(
            data: responseData,
            serverID: server.id,
            serverName: server.name
        )
    }

    func callTool(
        name: String,
        arguments: [String: Any],
        on server: LocalMCPServerConfiguration,
        userApproved: Bool
    ) async throws -> String {
        guard server.isEnabled else {
            throw LocalMCPError.serverDisabled
        }
        guard userApproved else {
            throw LocalMCPError.confirmationRequired
        }
        let reqData = try LocalMCPJSONRPCCodec.makeRequestData(
            id: 2,
            method: "tools/call",
            params: ["name": name, "arguments": arguments]
        )
        let responseData = try await sendRawJSONRPC(reqData, to: server)
        return try LocalMCPJSONRPCCodec.parseToolCallText(from: responseData)
    }

    private func sendRawJSONRPC(
        _ payload: Data,
        to server: LocalMCPServerConfiguration
    ) async throws -> Data {
        switch server.transport {
        case .httpLocalhost:
            guard LocalMCPJSONRPCCodec.isLoopbackURL(server.commandOrURL),
                  let url = URL(string: server.commandOrURL)
            else {
                throw LocalMCPError.nonLoopbackHostRejected
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 10
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.httpBody = payload
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw LocalMCPError.httpStatus(http.statusCode)
            }
            return data

        case .stdio:
            #if os(macOS)
            return try await runStdioJSONRPC(payload: payload, command: server.commandOrURL, arguments: server.arguments)
            #else
            throw LocalMCPError.stdioUnavailableOnMobile
            #endif
        }
    }

    #if os(macOS)
    private func runStdioJSONRPC(
        payload: Data,
        command: String,
        arguments: [String]
    ) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            if command.hasPrefix("/") {
                process.executableURL = URL(fileURLWithPath: command)
                process.arguments = arguments
            } else {
                process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                process.arguments = [command] + arguments
            }

            let stdinPipe = Pipe()
            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardInput = stdinPipe
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
                return
            }

            var linePayload = payload
            linePayload.append(0x0A)
            stdinPipe.fileHandleForWriting.write(linePayload)
            try? stdinPipe.fileHandleForWriting.close()

            DispatchQueue.global(qos: .userInitiated).async {
                let deadline = Date().addingTimeInterval(8)
                while process.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if process.isRunning {
                    process.terminate()
                }
                let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                if outData.isEmpty {
                    let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    let errMsg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: LocalMCPError.serverError(errMsg?.isEmpty == false ? errMsg! : "Empty MCP response"))
                    return
                }
                let firstJSONLine = outData
                    .split(separator: 0x0A)
                    .map { Data($0) }
                    .first(where: { (try? JSONSerialization.jsonObject(with: $0)) != nil }) ?? outData
                continuation.resume(returning: firstJSONLine)
            }
        }
    }
    #endif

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
    case nonLoopbackHostRejected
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
        case .nonLoopbackHostRejected:
            String(localized: "Local MCP HTTP servers must point strictly to localhost or 127.0.0.1.")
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
