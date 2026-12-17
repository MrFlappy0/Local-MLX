import Foundation
import Network
import Observation

private enum CompletionStreamRaceResult: Sendable {
    case sourceCompleted
    case sourceFailed
    case timedOut
    case cancelled
}

actor LocalAPIRequestLimiter {
    static let maximumRequestsPerMinute = 30

    private var activeCompletions = 0
    private var requestTimes: [Date] = []

    func acquire(at now: Date = .now) -> Bool {
        let cutoff = now.addingTimeInterval(-60)
        requestTimes.removeAll { $0 <= cutoff }
        guard activeCompletions == 0,
              requestTimes.count < Self.maximumRequestsPerMinute
        else { return false }

        activeCompletions = 1
        requestTimes.append(now)
        return true
    }

    func release() {
        guard activeCompletions > 0 else { return }
        activeCompletions = 0
    }
}

@MainActor
@Observable
final class LocalAPIServer {
    typealias ModelProvider = @MainActor @Sendable () -> LocalAPIModel?
    typealias CompletionProvider = @MainActor @Sendable (
        [LocalAPIMessage],
        GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error>
    typealias EventCompletionProvider = @MainActor @Sendable (
        [LocalAPIMessage],
        GenerationSettings
    ) async throws -> AsyncThrowingStream<LocalExternalCompletionEvent, Error>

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
    private let completionLimiter = LocalAPIRequestLimiter()
    private var listener: NWListener?
    private var modelProvider: ModelProvider?
    private var completionProvider: CompletionProvider?
    private var eventCompletionProvider: EventCompletionProvider?

    init() {
        if useStaticToken {
            ensureStaticTokenLoaded()
        }
    }

    var baseURL: String {
        "http://127.0.0.1:\(port)/v1"
    }

    var isConfigured: Bool {
        modelProvider != nil && (completionProvider != nil || eventCompletionProvider != nil)
    }

    var currentModel: LocalAPIModel? {
        modelProvider?()
    }

    func configure(
        modelProvider: @escaping ModelProvider,
        completionProvider: @escaping CompletionProvider,
        eventCompletionProvider: EventCompletionProvider? = nil
    ) {
        self.modelProvider = modelProvider
        self.completionProvider = completionProvider
        self.eventCompletionProvider = eventCompletionProvider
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
            newListener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor [weak self] in
                    guard let self else {
                        connection.cancel()
                        return
                    }
                    self.accept(connection)
                }
            }
            newListener.stateUpdateHandler = { [weak self, weak newListener] state in
                Task { @MainActor [weak self, weak newListener] in
                    guard let self, let newListener, self.listener === newListener else { return }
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

    private var activeConnections: [ObjectIdentifier: NWConnection] = [:]

    func stop() {
        listener?.cancel()
        listener = nil
        for connection in activeConnections.values {
            connection.cancel()
        }
        activeConnections.removeAll()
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
        guard activeConnections.count < 8 else {
            connection.cancel()
            return
        }
        let token = accessToken
        let modelProvider = self.modelProvider
        let completionProvider = self.completionProvider
        let eventCompletionProvider = self.eventCompletionProvider
        let completionLimiter = self.completionLimiter
        let connectionID = ObjectIdentifier(connection)
        activeConnections[connectionID] = connection
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            await Self.handleConnection(
                connection,
                expectedToken: token,
                modelProvider: modelProvider,
                completionProvider: completionProvider,
                eventCompletionProvider: eventCompletionProvider,
                completionLimiter: completionLimiter
            )
            _ = await MainActor.run { [weak self] in
                self?.activeConnections.removeValue(forKey: connectionID)
            }
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .failed, .cancelled:
                task.cancel()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private nonisolated static func handleConnection(
        _ connection: NWConnection,
        expectedToken: String?,
        modelProvider: ModelProvider?,
        completionProvider: CompletionProvider?,
        eventCompletionProvider: EventCompletionProvider?,
        completionLimiter: LocalAPIRequestLimiter
    ) async {
        defer {
            connection.stateUpdateHandler = nil
            connection.cancel()
        }

        do {
            let request = try await readRequest(from: connection)
            guard let expectedToken,
                  let authHeader = request.headers["authorization"],
                  constantTimeEquals(authHeader, "Bearer \(expectedToken)")
            else {
                try await send(
                    errorResponse(status: 401, message: "A valid local API token is required."),
                    on: connection
                )
                return
            }

            if request.method == "GET", request.path == "/v1/health" {
                try await sendHealth(on: connection, modelProvider: modelProvider)
                return
            }

            if request.method == "GET", request.path == "/v1/models" {
                try await sendModels(on: connection, modelProvider: modelProvider)
                return
            }

            guard request.method == "POST", request.path == "/v1/chat/completions" else {
                try await send(
                    errorResponse(status: 404, message: "The requested endpoint is not available."),
                    on: connection
                )
                return
            }

            guard request.headers["content-type"]?.lowercased().contains("application/json") == true else {
                try await send(
                    errorResponse(status: 415, message: "Send a JSON request body."),
                    on: connection
                )
                return
            }

            let apiRequest: LocalAPIChatRequest
            do {
                apiRequest = try JSONDecoder().decode(LocalAPIChatRequest.self, from: request.body)
            } catch {
                try await send(
                    errorResponse(status: 400, message: "The chat completion request is invalid."),
                    on: connection
                )
                return
            }

            guard let model = await modelProvider?() else {
                try await send(
                    errorResponse(status: 503, message: "No local model is loaded."),
                    on: connection
                )
                return
            }
            guard apiRequest.model == model.id else {
                try await send(
                    errorResponse(status: 404, message: "The requested model is not loaded."),
                    on: connection
                )
                return
            }

            guard !apiRequest.messages.isEmpty,
                  apiRequest.messages.allSatisfy({
                      ["system", "developer", "user", "assistant"].contains($0.role.lowercased())
                  })
            else {
                try await send(
                    errorResponse(status: 400, message: "Messages must use system, developer, user, or assistant roles."),
                    on: connection
                )
                return
            }

            guard eventCompletionProvider != nil || completionProvider != nil else {
                try await send(
                    errorResponse(status: 503, message: "The local inference provider is unavailable."),
                    on: connection
                )
                return
            }

            guard await completionLimiter.acquire() else {
                try await send(
                    errorResponse(
                        status: 429,
                        message: "The local inference server is busy or its request rate limit was reached."
                    ),
                    on: connection
                )
                return
            }

            do {
                let prepared = prepareRequest(apiRequest)
                let eventStream: AsyncThrowingStream<LocalExternalCompletionEvent, Error>
                if let eventCompletionProvider {
                    eventStream = try await eventCompletionProvider(prepared.messages, prepared.settings)
                } else if let completionProvider {
                    let textStream = try await completionProvider(prepared.messages, prepared.settings)
                    let (wrapped, continuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
                    let bridgeTask = Task {
                        do {
                            for try await chunk in textStream {
                                try Task.checkCancellation()
                                continuation.yield(.text(chunk))
                            }
                            continuation.yield(.completed(finishReason: "stop", promptTokens: nil, completionTokens: nil))
                            continuation.finish()
                        } catch {
                            continuation.finish(throwing: error)
                        }
                    }
                    continuation.onTermination = { @Sendable termination in
                        if case .cancelled = termination {
                            bridgeTask.cancel()
                        }
                    }
                    eventStream = wrapped
                } else {
                    throw LocalAPIServerError.providerUnavailable
                }

                let timedStream = completionStreamWithTimeout(eventStream, timeout: .seconds(300))
                if apiRequest.stream ?? false {
                    try await sendStreaming(timedStream, model: model, on: connection)
                } else {
                    try await sendCompletion(
                        timedStream,
                        model: model,
                        jsonMode: prepared.settings.jsonModeEnabled,
                        on: connection
                    )
                }
            } catch {
                await completionLimiter.release()
                throw error
            }
            await completionLimiter.release()
        } catch let error as LocalAPIHTTPError {
            try? await send(errorResponse(status: error.status, message: error.message), on: connection)
        } catch let error as LocalChatEngineError {
            switch error {
            case .invalidExternalMessages, .externalRequestMustEndWithUser, .unsupportedExternalRole:
                try? await send(errorResponse(status: 400, message: error.localizedDescription), on: connection)
            default:
                try? await send(errorResponse(status: 500, message: error.localizedDescription), on: connection)
            }
        } catch {
            try? await send(
                errorResponse(status: 500, message: error.localizedDescription),
                on: connection
            )
        }
    }

    nonisolated static func completionStreamWithTimeout(
        _ source: AsyncThrowingStream<LocalExternalCompletionEvent, Error>,
        timeout: Duration
    ) -> AsyncThrowingStream<LocalExternalCompletionEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
        let task = Task {
            let result = await withTaskGroup(of: CompletionStreamRaceResult.self) { group in
                group.addTask {
                    do {
                        for try await event in source {
                            try Task.checkCancellation()
                            continuation.yield(event)
                        }
                        return .sourceCompleted
                    } catch {
                        guard !Task.isCancelled else { return .cancelled }
                        continuation.finish(throwing: error)
                        return .sourceFailed
                    }
                }
                group.addTask {
                    do {
                        try await Task.sleep(for: timeout)
                        return .timedOut
                    } catch {
                        return .cancelled
                    }
                }

                let result = await group.next() ?? .cancelled
                group.cancelAll()
                return result
            }

            switch result {
            case .sourceCompleted:
                continuation.finish()
            case .timedOut:
                continuation.finish(throwing: LocalAPIHTTPError(
                    status: 504,
                    message: "The local model did not complete the response before the time limit."
                ))
            case .sourceFailed:
                break
            case .cancelled:
                continuation.finish(throwing: CancellationError())
            }
        }
        continuation.onTermination = { @Sendable termination in
            if case .cancelled = termination {
                task.cancel()
            }
        }
        return stream
    }

    private nonisolated static func sendHealth(
        on connection: NWConnection,
        modelProvider: ModelProvider?
    ) async throws {
        let currentModel = await modelProvider?()
        var payload: [String: Any] = [
            "status": "ok",
            "model_loaded": currentModel != nil,
        ]
        if let currentModel {
            payload["model_id"] = currentModel.id
            payload["model_name"] = currentModel.name
        }
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        try await send(jsonResponse(status: 200, body: data), on: connection)
    }

    private nonisolated static func sendModels(
        on connection: NWConnection,
        modelProvider: ModelProvider?
    ) async throws {
        let currentModel = await modelProvider?()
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
        try await send(jsonResponse(status: 200, body: data), on: connection)
    }

    private nonisolated static func sendCompletion(
        _ stream: AsyncThrowingStream<LocalExternalCompletionEvent, Error>,
        model: LocalAPIModel,
        jsonMode: Bool,
        on connection: NWConnection
    ) async throws {
        var content = ""
        var finishReason = "stop"
        var usage: LocalAPIUsage?
        for try await event in stream {
            try Task.checkCancellation()
            switch event {
            case .text(let chunk):
                content.append(contentsOf: chunk)
            case .completed(let reason, let promptTokens, let completionTokens):
                finishReason = reason
                if promptTokens != nil || completionTokens != nil {
                    let prompt = promptTokens ?? 0
                    let completion = completionTokens ?? 0
                    usage = LocalAPIUsage(
                        promptTokens: prompt,
                        completionTokens: completion,
                        totalTokens: prompt + completion
                    )
                }
            }
        }
        if jsonMode {
            content = cleanedJSONOutput(content)
            guard let jsonData = content.data(using: .utf8),
                  (try? JSONSerialization.jsonObject(with: jsonData, options: [.fragmentsAllowed])) != nil
            else {
                throw LocalAPIHTTPError(status: 502, message: "The local model did not return valid JSON.")
            }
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
                    finishReason: finishReason
                ),
            ],
            usage: usage
        )
        try await send(
            jsonResponse(status: 200, body: try JSONEncoder().encode(response)),
            on: connection
        )
    }

    private nonisolated static func sendStreaming(
        _ stream: AsyncThrowingStream<LocalExternalCompletionEvent, Error>,
        model: LocalAPIModel,
        on connection: NWConnection
    ) async throws {
        let id = "chatcmpl-\(UUID().uuidString.lowercased())"
        let created = Int(Date.now.timeIntervalSince1970)
        let encoder = JSONEncoder()
        let headers = Data(
            "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n".utf8
        )
        try await send(headers, on: connection, finishConnection: false)

        do {
            var finishReason = "stop"
            var usage: LocalAPIUsage?

            for try await event in stream {
                try Task.checkCancellation()
                switch event {
                case .text(let chunk):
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
                    let encoded = try encoder.encode(response)
                    var frame = Data("data: ".utf8)
                    frame.append(encoded)
                    frame.append(Data("\n\n".utf8))
                    try await sendChunk(frame, on: connection)
                case .completed(let reason, let promptTokens, let completionTokens):
                    finishReason = reason
                    if promptTokens != nil || completionTokens != nil {
                        let prompt = promptTokens ?? 0
                        let completion = completionTokens ?? 0
                        usage = LocalAPIUsage(
                            promptTokens: prompt,
                            completionTokens: completion,
                            totalTokens: prompt + completion
                        )
                    }
                }
            }

            let final = LocalAPIStreamChunk(
                id: id,
                object: "chat.completion.chunk",
                created: created,
                model: model.id,
                choices: [LocalAPIStreamChoice(
                    index: 0,
                    delta: LocalAPIMessage(role: "assistant", content: ""),
                    finishReason: finishReason
                )],
                usage: usage
            )
            let encodedFinal = try encoder.encode(final)
            var finalFrame = Data("data: ".utf8)
            finalFrame.append(encodedFinal)
            finalFrame.append(Data("\n\ndata: [DONE]\n\n".utf8))
            try await sendChunk(finalFrame, on: connection)
            try await send(Data("0\r\n\r\n".utf8), on: connection, finishConnection: true)
        } catch {
            // Headers were already sent; emit an SSE error event and terminate the chunked body without [DONE] or finish_reason: "stop".
            let payload: [String: Any] = [
                "error": [
                    "message": error.localizedDescription,
                    "type": "server_error",
                ],
            ]
            let errorData = (try? JSONSerialization.data(withJSONObject: payload))
                ?? Data("{\"error\":{\"message\":\"Stream failed\",\"type\":\"server_error\"}}".utf8)
            var sseError = Data("data: ".utf8)
            sseError.append(errorData)
            sseError.append(Data("\n\n".utf8))
            try? await sendChunk(sseError, on: connection)
            try? await send(Data("0\r\n\r\n".utf8), on: connection, finishConnection: true)
        }
    }

    private nonisolated static func readRequest(
        from connection: NWConnection,
        timeoutSeconds: TimeInterval = 15
    ) async throws -> LocalAPIHTTPRequest {
        try await withThrowingTaskGroup(of: LocalAPIHTTPRequest.self) { group in
            group.addTask {
                var buffer = Data()
                while true {
                    try Task.checkCancellation()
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
            group.addTask {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                connection.cancel()
                throw LocalAPIHTTPError(status: 408, message: "The HTTP request timed out.")
            }
            guard let result = try await group.next() else {
                throw LocalAPIHTTPError(status: 408, message: "The HTTP request timed out.")
            }
            group.cancelAll()
            return result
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

    nonisolated static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let lhsBytes = Array(lhs.utf8)
        let rhsBytes = Array(rhs.utf8)
        let maxCount = max(lhsBytes.count, rhsBytes.count)
        var diff: UInt8 = lhsBytes.count == rhsBytes.count ? 0 : 1
        for index in 0..<maxCount {
            let a: UInt8 = index < lhsBytes.count ? lhsBytes[index] : 0
            let b: UInt8 = index < rhsBytes.count ? rhsBytes[index] : 0
            diff |= (a ^ b)
        }
        return diff == 0
    }

    nonisolated static func parseRequest(_ data: Data) throws -> LocalAPIHTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: separator) else {
            guard data.count <= 16_384 else {
                throw LocalAPIHTTPError(status: 431, message: "The HTTP headers are too large.")
            }
            return nil
        }
        guard headerRange.lowerBound <= 16_384 else {
            throw LocalAPIHTTPError(status: 431, message: "The HTTP headers are too large.")
        }

        let headerData = data[..<headerRange.lowerBound]
        guard let headerText = String(bytes: headerData, encoding: .utf8) else {
            throw LocalAPIHTTPError(status: 400, message: "The HTTP headers are not valid UTF-8.")
        }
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
            if line.isEmpty { continue }
            guard let colon = line.firstIndex(of: ":") else {
                throw LocalAPIHTTPError(status: 400, message: "The HTTP headers are malformed.")
            }
            let key = line[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else {
                throw LocalAPIHTTPError(status: 400, message: "The HTTP headers are malformed.")
            }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            if key == "content-length", let existing = headers[key], existing != value {
                throw LocalAPIHTTPError(status: 400, message: "Conflicting Content-Length headers.")
            }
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
        let rawTarget = String(requestParts[1])
        let splitPath = rawTarget.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
        let path = (splitPath?.isEmpty == false ? splitPath : nil) ?? "/"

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
        case 408: "Request Timeout"
        case 413: "Payload Too Large"
        case 415: "Unsupported Media Type"
        case 429: "Too Many Requests"
        case 431: "Request Header Fields Too Large"
        case 500: "Internal Server Error"
        case 502: "Bad Gateway"
        case 503: "Service Unavailable"
        case 504: "Gateway Timeout"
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
