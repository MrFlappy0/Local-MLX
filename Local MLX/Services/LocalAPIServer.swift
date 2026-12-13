import Foundation
import Network
import Observation
import Security

nonisolated enum LocalAPIIntegrationPreset: String, CaseIterable, Identifiable, Sendable {
    case continueDev
    case cursor
    case zed
    case claudeCode

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .continueDev: "Continue"
        case .cursor: "Cursor"
        case .zed: "Zed"
        case .claudeCode: "Claude Code"
        }
    }

    var symbol: String {
        switch self {
        case .continueDev: "terminal"
        case .cursor: "cursorarrow.rays"
        case .zed: "bolt.horizontal"
        case .claudeCode: "chevron.left.forwardslash.chevron.right"
        }
    }

    func configurationSnippet(baseURL: String, modelID: String, token: String) -> String {
        let safeModel = modelID.isEmpty ? "local-mlx-model" : modelID
        let safeToken = token.isEmpty ? "YOUR_LOCAL_API_TOKEN" : token
        switch self {
        case .continueDev:
            return """
            {
              "models": [
                {
                  "title": "Local MLX (\(safeModel))",
                  "provider": "openai",
                  "model": "\(safeModel)",
                  "apiBase": "\(baseURL)",
                  "apiKey": "\(safeToken)"
                }
              ]
            }
            """
        case .cursor:
            return """
            OpenAI Base URL: \(baseURL)
            API Key: \(safeToken)
            Model Name: \(safeModel)
            """
        case .zed:
            return """
            {
              "language_models": {
                "openai_compatible": {
                  "Local MLX": {
                    "api_url": "\(baseURL)",
                    "available_models": [
                      { "name": "\(safeModel)", "display_name": "Local MLX", "max_tokens": 32768 }
                    ]
                  }
                }
              }
            }
            """
        case .claudeCode:
            return """
            export OPENAI_BASE_URL="\(baseURL)"
            export OPENAI_API_KEY="\(safeToken)"
            export OPENAI_MODEL="\(safeModel)"
            """
        }
    }
}

private nonisolated enum LocalAPIKeychainStore {
    private static let service = "com.theonoel.LocalMLX.localAPI"
    private static let account = "staticToken"

    static func loadToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty
        else { return nil }
        return token
    }

    static func saveToken(_ token: String) {
        guard let data = token.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var newItem = query
            newItem.merge(attributes) { _, new in new }
            _ = SecItemAdd(newItem as CFDictionary, nil)
        }
    }
}

nonisolated struct LocalAPIModel: Equatable, Sendable {
    let id: String
    let name: String
}

nonisolated struct LocalAPIMessage: Codable, Equatable, Sendable {
    let role: String
    let content: String
}

@MainActor
@Observable
final class LocalAPIServer {
    typealias ModelProvider = @MainActor @Sendable () -> LocalAPIModel?
    typealias CompletionProvider = @MainActor @Sendable (
        [LocalAPIMessage],
        GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error>

    private static let useStaticTokenKey = "localMLX.localAPI.useStaticToken"

    private(set) var isRunning = false
    private(set) var accessToken: String?
    private(set) var lastError: String?
    var port = 12_345
    var useStaticToken: Bool = UserDefaults.standard.bool(forKey: useStaticTokenKey) {
        didSet {
            UserDefaults.standard.set(useStaticToken, forKey: Self.useStaticTokenKey)
            if useStaticToken {
                ensureStaticTokenLoaded()
            }
        }
    }
    private(set) var staticToken: String = ""

    private let queue = DispatchQueue(label: "dev.localmlx.api-server")
    private var listener: NWListener?
    private var modelProvider: ModelProvider?
    private var completionProvider: CompletionProvider?

    var baseURL: String {
        "http://127.0.0.1:\(port)/v1"
    }

    var isConfigured: Bool {
        modelProvider != nil && completionProvider != nil
    }

    var currentModel: LocalAPIModel? {
        modelProvider?()
    }

    func configure(
        modelProvider: @escaping ModelProvider,
        completionProvider: @escaping CompletionProvider
    ) {
        self.modelProvider = modelProvider
        self.completionProvider = completionProvider
    }

    func start() {
        guard listener == nil else { return }
        guard isConfigured else {
            lastError = String(localized: "Load a local model before starting the API server.")
            return
        }
        guard currentModel != nil else {
            lastError = String(localized: "Load a local model before starting the API server.")
            return
        }
        guard let rawPort = UInt16(exactly: port), rawPort > 0,
              let endpointPort = NWEndpoint.Port(rawValue: rawPort)
        else {
            lastError = String(localized: "Enter a valid local port from 1 to 65535.")
            return
        }

        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(
                host: .ipv4(.loopback),
                port: endpointPort
            )

            let newListener = try NWListener(using: parameters)
            newListener.newConnectionLimit = 8
            newListener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor [weak self] in
                    guard let self else {
                        connection.cancel()
                        return
                    }
                    self.accept(connection)
                }
            }
            newListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.lastError = nil
                    case .failed(let error):
                        self.isRunning = false
                        self.lastError = error.localizedDescription
                        self.listener?.cancel()
                        self.listener = nil
                        self.accessToken = nil
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }
            }

            port = Int(rawPort)
            if useStaticToken {
                ensureStaticTokenLoaded()
                accessToken = staticToken
            } else {
                accessToken = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            }
            lastError = nil
            listener = newListener
            newListener.start(queue: queue)
        } catch {
            lastError = error.localizedDescription
            isRunning = false
            accessToken = nil
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        accessToken = nil
        isRunning = false
        lastError = nil
    }

    func regenerateStaticToken() {
        let nextToken = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        staticToken = nextToken
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            LocalAPIKeychainStore.saveToken(nextToken)
        }
        if isRunning && useStaticToken {
            accessToken = nextToken
        }
    }

    private func ensureStaticTokenLoaded() {
        if !staticToken.isEmpty { return }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
           let saved = LocalAPIKeychainStore.loadToken() {
            staticToken = saved
            return
        }
        regenerateStaticToken()
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        Task { @MainActor [weak self] in
            guard let self else {
                connection.cancel()
                return
            }
            await self.handle(connection)
        }
    }

    private func handle(_ connection: NWConnection) async {
        defer { connection.cancel() }

        do {
            let request = try await Self.readRequest(from: connection)
            guard let token = accessToken,
                  request.headers["authorization"] == "Bearer \(token)"
            else {
                try await Self.send(
                    Self.errorResponse(status: 401, message: "A valid local API token is required."),
                    on: connection
                )
                return
            }

            if request.method == "GET", request.path == "/v1/models" {
                try await sendModels(on: connection)
                return
            }

            guard request.method == "POST", request.path == "/v1/chat/completions" else {
                try await Self.send(
                    Self.errorResponse(status: 404, message: "The requested endpoint is not available."),
                    on: connection
                )
                return
            }

            guard request.headers["content-type"]?.lowercased().contains("application/json") == true else {
                try await Self.send(
                    Self.errorResponse(status: 415, message: "Send a JSON request body."),
                    on: connection
                )
                return
            }

            let apiRequest: LocalAPIChatRequest
            do {
                apiRequest = try JSONDecoder().decode(LocalAPIChatRequest.self, from: request.body)
            } catch {
                try await Self.send(
                    Self.errorResponse(status: 400, message: "The chat completion request is invalid."),
                    on: connection
                )
                return
            }

            guard let model = modelProvider?() else {
                try await Self.send(
                    Self.errorResponse(status: 503, message: "No local model is loaded."),
                    on: connection
                )
                return
            }
            guard apiRequest.model == model.id else {
                try await Self.send(
                    Self.errorResponse(status: 404, message: "The requested model is not loaded."),
                    on: connection
                )
                return
            }

            guard !apiRequest.messages.isEmpty,
                  apiRequest.messages.allSatisfy({
                      ["system", "developer", "user", "assistant"].contains($0.role.lowercased())
                  })
            else {
                try await Self.send(
                    Self.errorResponse(status: 400, message: "Messages must use system, developer, user, or assistant roles."),
                    on: connection
                )
                return
            }

            guard let completionProvider else {
                try await Self.send(
                    Self.errorResponse(status: 503, message: "The local inference provider is unavailable."),
                    on: connection
                )
                return
            }

            let prepared = Self.prepareRequest(apiRequest)
            let stream = try await completionProvider(prepared.messages, prepared.settings)
            if apiRequest.stream ?? false {
                try await sendStreaming(stream, model: model, on: connection)
            } else {
                try await sendCompletion(
                    stream,
                    model: model,
                    jsonMode: prepared.settings.jsonModeEnabled,
                    on: connection
                )
            }
        } catch let error as LocalAPIHTTPError {
            try? await Self.send(Self.errorResponse(status: error.status, message: error.message), on: connection)
        } catch {
            try? await Self.send(
                Self.errorResponse(status: 500, message: error.localizedDescription),
                on: connection
            )
        }
    }

    private func sendModels(on connection: NWConnection) async throws {
        let currentModel = modelProvider?()
        let models: [LocalAPIModelResponse]
        if let currentModel {
            models = [LocalAPIModelResponse(
                id: currentModel.id,
                object: "model",
                created: 0,
                ownedBy: "local-mlx"
            )]
        } else {
            models = []
        }
        let response = LocalAPIModelsResponse(object: "list", data: models)
        let data = try JSONEncoder().encode(response)
        try await Self.send(Self.jsonResponse(status: 200, body: data), on: connection)
    }

    private func sendCompletion(
        _ stream: AsyncThrowingStream<String, Error>,
        model: LocalAPIModel,
        jsonMode: Bool,
        on connection: NWConnection
    ) async throws {
        var content = ""
        for try await chunk in stream {
            content.append(contentsOf: chunk)
        }
        if jsonMode {
            content = Self.cleanedJSONOutput(content)
        }

        let response = LocalAPICompletionResponse(
            id: "chatcmpl-\(UUID().uuidString.lowercased())",
            object: "chat.completion",
            created: Int(Date.now.timeIntervalSince1970),
            model: model.id,
            choices: [
                LocalAPICompletionChoice(
                    index: 0,
                    message: LocalAPIMessage(role: "assistant", content: content),
                    finishReason: "stop"
                ),
            ]
        )
        try await Self.send(
            Self.jsonResponse(status: 200, body: try JSONEncoder().encode(response)),
            on: connection
        )
    }

    private func sendStreaming(
        _ stream: AsyncThrowingStream<String, Error>,
        model: LocalAPIModel,
        on connection: NWConnection
    ) async throws {
        let id = "chatcmpl-\(UUID().uuidString.lowercased())"
        let created = Int(Date.now.timeIntervalSince1970)
        let headers = Data(
            "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n".utf8
        )
        try await Self.send(headers, on: connection, finishConnection: false)

        for try await chunk in stream {
            let response = LocalAPIStreamChunk(
                id: id,
                object: "chat.completion.chunk",
                created: created,
                model: model.id,
                choices: [LocalAPIStreamChoice(
                    index: 0,
                    delta: LocalAPIMessage(role: "assistant", content: chunk),
                    finishReason: nil
                )]
            )
            try await Self.sendChunk(
                Data("data: \(String(decoding: try JSONEncoder().encode(response), as: UTF8.self))\n\n".utf8),
                on: connection
            )
        }

        let final = LocalAPIStreamChunk(
            id: id,
            object: "chat.completion.chunk",
            created: created,
            model: model.id,
            choices: [LocalAPIStreamChoice(
                index: 0,
                delta: LocalAPIMessage(role: "assistant", content: ""),
                finishReason: "stop"
            )]
        )
        try await Self.sendChunk(
            Data("data: \(String(decoding: try JSONEncoder().encode(final), as: UTF8.self))\n\ndata: [DONE]\n\n".utf8),
            on: connection
        )
        try await Self.send(Data("0\r\n\r\n".utf8), on: connection, finishConnection: true)
    }

    private nonisolated static func readRequest(from connection: NWConnection) async throws -> LocalAPIHTTPRequest {
        var buffer = Data()
        while true {
            let (chunk, isComplete) = try await receive(from: connection)
            buffer.append(chunk)
            if let request = try parseRequest(buffer) {
                return request
            }
            if isComplete {
                throw LocalAPIHTTPError(status: 400, message: "The HTTP request ended before its body was complete.")
            }
        }
    }

    private nonisolated static func receive(from connection: NWConnection) async throws -> (Data, Bool) {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(Data, Bool), Error>) in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: (data ?? Data(), isComplete))
                }
            }
        }
    }

    nonisolated static func parseRequest(_ data: Data) throws -> LocalAPIHTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: separator) else {
            guard data.count <= 16_384 else {
                throw LocalAPIHTTPError(status: 431, message: "The HTTP headers are too large.")
            }
            return nil
        }

        let headerData = data[..<headerRange.lowerBound]
        let headerText = String(decoding: headerData, as: UTF8.self)
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            throw LocalAPIHTTPError(status: 400, message: "The HTTP request line is missing.")
        }
        let requestParts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard requestParts.count == 3,
              requestParts[2].hasPrefix("HTTP/1.")
        else {
            throw LocalAPIHTTPError(status: 400, message: "The HTTP request line is invalid.")
        }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            headers[key] = value
        }

        guard headers["transfer-encoding"] == nil else {
            throw LocalAPIHTTPError(status: 400, message: "Chunked request bodies are not supported.")
        }
        let length = Int(headers["content-length"] ?? "0") ?? -1
        guard (0...1_048_576).contains(length) else {
            throw LocalAPIHTTPError(status: 413, message: "The request body is invalid or exceeds 1 MB.")
        }
        let bodyStart = headerRange.upperBound
        guard data.count >= bodyStart + length else { return nil }
        let body = data.subdata(in: bodyStart..<(bodyStart + length))
        let path = String(requestParts[1]).split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"

        return LocalAPIHTTPRequest(
            method: String(requestParts[0]).uppercased(),
            path: path,
            headers: headers,
            body: body
        )
    }

    nonisolated static func jsonResponse(status: Int, body: Data) -> Data {
        let reason = reasonPhrase(for: status)
        let header = Data(
            "HTTP/1.1 \(status) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8
        )
        return header + body
    }

    nonisolated static func errorResponse(status: Int, message: String) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: [
            "error": ["message": message, "type": "invalid_request_error"],
        ])) ?? Data("{\"error\":{\"message\":\"Request failed\"}}".utf8)
        return jsonResponse(status: status, body: body)
    }

    private nonisolated static func reasonPhrase(for status: Int) -> String {
        switch status {
        case 200: "OK"
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 404: "Not Found"
        case 413: "Payload Too Large"
        case 415: "Unsupported Media Type"
        case 431: "Request Header Fields Too Large"
        case 500: "Internal Server Error"
        case 503: "Service Unavailable"
        default: "Error"
        }
    }

    private nonisolated static func send(
        _ data: Data,
        on connection: NWConnection,
        finishConnection: Bool = true
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(
                content: data,
                contentContext: finishConnection ? .finalMessage : .defaultMessage,
                isComplete: true,
                completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            )
        }
    }

    private nonisolated static func sendChunk(_ data: Data, on connection: NWConnection) async throws {
        let prefix = Data(String(data.count, radix: 16).utf8)
        try await send(prefix + Data("\r\n".utf8) + data + Data("\r\n".utf8), on: connection, finishConnection: false)
    }
    nonisolated static func prepareRequest(_ apiRequest: LocalAPIChatRequest) -> (messages: [LocalAPIMessage], settings: GenerationSettings) {
        var messages = apiRequest.messages.map { message in
            let role = message.role.lowercased()
            return LocalAPIMessage(
                role: role == "developer" ? "system" : role,
                content: message.content
            )
        }

        let responseFormatType = apiRequest.responseFormat?.type.lowercased()
        let isJSONMode = responseFormatType == "json_object" || responseFormatType == "json_schema"
        let schemaText = apiRequest.responseFormat?.schemaSummary ?? ""

        if isJSONMode {
            let constraint: String
            if !schemaText.isEmpty {
                constraint = "Respond ONLY with a valid JSON document matching this JSON Schema (no markdown fences, no commentary):\n\(schemaText)"
            } else {
                constraint = "Respond ONLY with a single valid JSON object (no markdown fences, no commentary)."
            }
            if let firstIndex = messages.indices.first, messages[firstIndex].role == "system" {
                messages[firstIndex] = LocalAPIMessage(
                    role: "system",
                    content: "\(messages[firstIndex].content)\n\n\(constraint)"
                )
            } else {
                messages.insert(LocalAPIMessage(role: "system", content: constraint), at: 0)
            }
        }

        let settings = GenerationSettings(
            temperature: apiRequest.temperature ?? GenerationSettings.defaultTemperature,
            topP: apiRequest.topP ?? GenerationSettings.defaultTopP,
            maxOutputTokens: apiRequest.maxTokens ?? GenerationSettings.defaultMaxOutputTokens,
            seed: apiRequest.seed,
            stopSequences: apiRequest.stop?.values ?? [],
            jsonModeEnabled: isJSONMode,
            jsonSchema: schemaText
        )
        return (messages, settings)
    }

    nonisolated static func cleanedJSONOutput(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            trimmed = trimmed
                .replacingOccurrences(of: #"^```[a-zA-Z0-9_-]*\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s*```$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }
}

nonisolated struct LocalAPIStopParameter: Decodable, Equatable, Sendable {
    let values: [String]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let single = try? container.decode(String.self) {
            self.values = [single]
        } else if let array = try? container.decode([String].self) {
            self.values = array
        } else {
            self.values = []
        }
    }
}

nonisolated struct LocalAPIResponseFormat: Decodable, Sendable {
    let type: String
    let schemaSummary: String

    private enum CodingKeys: String, CodingKey {
        case type
        case jsonSchema = "json_schema"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        if let rawValue = try container.decodeIfPresent(AnyCodableJSON.self, forKey: .jsonSchema),
           let data = try? JSONSerialization.data(withJSONObject: rawValue.value, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            self.schemaSummary = text
        } else {
            self.schemaSummary = ""
        }
    }
}

private nonisolated struct AnyCodableJSON: @unchecked Sendable, Decodable {
    let value: Any

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let dict = try? container.decode([String: AnyCodableJSON].self) {
            self.value = dict.mapValues(\.value)
        } else if let arr = try? container.decode([AnyCodableJSON].self) {
            self.value = arr.map(\.value)
        } else if let str = try? container.decode(String.self) {
            self.value = str
        } else if let bool = try? container.decode(Bool.self) {
            self.value = bool
        } else if let num = try? container.decode(Double.self) {
            self.value = num
        } else {
            self.value = NSNull()
        }
    }
}

nonisolated enum LocalAPIServerError: Error, Sendable {
    case providerUnavailable
}

nonisolated struct LocalAPIHTTPRequest: Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data
}

nonisolated struct LocalAPIChatRequest: Decodable, Sendable {
    let model: String
    let messages: [LocalAPIMessage]
    let stream: Bool?
    let temperature: Double?
    let topP: Double?
    let maxTokens: Int?
    let seed: UInt64?
    let stop: LocalAPIStopParameter?
    let responseFormat: LocalAPIResponseFormat?

    private enum CodingKeys: String, CodingKey {
        case model
        case messages
        case stream
        case temperature
        case topP = "top_p"
        case maxTokens = "max_tokens"
        case seed
        case stop
        case responseFormat = "response_format"
    }
}

private nonisolated struct LocalAPIModelsResponse: Encodable, Sendable {
    let object: String
    let data: [LocalAPIModelResponse]
}

private nonisolated struct LocalAPIModelResponse: Encodable, Sendable {
    let id: String
    let object: String
    let created: Int
    let ownedBy: String

    private enum CodingKeys: String, CodingKey {
        case id
        case object
        case created
        case ownedBy = "owned_by"
    }
}

private nonisolated struct LocalAPICompletionResponse: Encodable, Sendable {
    let id: String
    let object: String
    let created: Int
    let model: String
    let choices: [LocalAPICompletionChoice]
}

private nonisolated struct LocalAPICompletionChoice: Encodable, Sendable {
    let index: Int
    let message: LocalAPIMessage
    let finishReason: String

    private enum CodingKeys: String, CodingKey {
        case index
        case message
        case finishReason = "finish_reason"
    }
}

private nonisolated struct LocalAPIStreamChunk: Encodable, Sendable {
    let id: String
    let object: String
    let created: Int
    let model: String
    let choices: [LocalAPIStreamChoice]
}

private nonisolated struct LocalAPIStreamChoice: Encodable, Sendable {
    let index: Int
    let delta: LocalAPIMessage
    let finishReason: String?

    private enum CodingKeys: String, CodingKey {
        case index
        case delta
        case finishReason = "finish_reason"
    }
}

nonisolated struct LocalAPIHTTPError: Error, Equatable, Sendable {
    let status: Int
    let message: String
}
