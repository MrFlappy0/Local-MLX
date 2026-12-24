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
        completionProvider: CompletionProvider? = nil,
        eventCompletionProvider: EventCompletionProvider? = nil
    ) {
        self.modelProvider = modelProvider
        self.completionProvider = completionProvider
        self.eventCompletionProvider = eventCompletionProvider
    }

    func start() {
        guard listener == nil else { return }
        guard isConfigured else {
            lastError = localizedString("Load a local model before starting the API server.")
            return
        }
        guard currentModel != nil else {
            lastError = localizedString("Load a local model before starting the API server.")
            return
        }
        guard let rawPort = UInt16(exactly: port), rawPort > 0,
              let endpointPort = NWEndpoint.Port(rawValue: rawPort)
        else {
            lastError = localizedString("Enter a valid local port from 1 to 65535.")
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
}
