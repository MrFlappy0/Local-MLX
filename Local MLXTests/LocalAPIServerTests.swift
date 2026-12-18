import Foundation
import Testing
@testable import Local_MLX

@Suite("Local API server")
struct LocalAPIServerTests {
    @Test("limits external generation concurrency and rolling request volume")
    func limitsExternalGenerationRequests() async {
        let limiter = LocalAPIRequestLimiter()
        let start = Date(timeIntervalSince1970: 1_000)

        let firstAccepted = await limiter.acquire(at: start)
        #expect(firstAccepted)
        let concurrentRejected = await limiter.acquire(at: start)
        #expect(!concurrentRejected)
        await limiter.release()

        for offset in 1..<LocalAPIRequestLimiter.maximumRequestsPerMinute {
            let accepted = await limiter.acquire(at: start.addingTimeInterval(Double(offset)))
            #expect(accepted)
            await limiter.release()
        }

        let rateLimited = await limiter.acquire(at: start.addingTimeInterval(30))
        #expect(!rateLimited)
        let acceptedAfterWindow = await limiter.acquire(at: start.addingTimeInterval(61))
        #expect(acceptedAfterWindow)
        await limiter.release()
    }

    @MainActor
    @Test("terminates a stalled completion stream with gateway timeout")
    func timesOutStalledCompletionStream() async throws {
        let (source, sourceContinuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
        defer { sourceContinuation.finish() }
        let timed = LocalAPIServer.completionStreamWithTimeout(source, timeout: .milliseconds(5))

        do {
            for try await _ in timed { }
            Issue.record("A stalled completion stream finished without a timeout.")
        } catch let error as LocalAPIHTTPError {
            #expect(error.status == 504)
        }
    }

    @Test("parses valid GET and POST HTTP requests and strips query parameters")
    func parsesValidRequests() throws {
        let getRaw = Data("GET /v1/models?filter=mlx HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer abc\r\n\r\n".utf8)
        let parsedGet = try LocalAPIServer.parseRequest(getRaw)
        let getReq = try #require(parsedGet)
        #expect(getReq.method == "GET")
        #expect(getReq.path == "/v1/models")
        #expect(getReq.headers["authorization"] == "Bearer abc")
        #expect(getReq.body.isEmpty)

        let body = Data(#"{"model":"m","messages":[{"role":"user","content":"hi"}]}"#.utf8)
        let postRaw = Data("post /v1/chat/completions HTTP/1.1\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body
        let parsedPost = try LocalAPIServer.parseRequest(postRaw)
        let postReq = try #require(parsedPost)
        #expect(postReq.method == "POST")
        #expect(postReq.path == "/v1/chat/completions")
        #expect(postReq.body == body)
    }

    @Test("returns nil for incomplete headers or body and enforces size/encoding limits")
    func enforcesHTTPParsingLimits() throws {
        let incompleteHeaders = Data("GET /v1/models HTTP/1.1\r\nHost: 127.0.0.1\r\n".utf8)
        #expect(try LocalAPIServer.parseRequest(incompleteHeaders) == nil)

        let incompleteBody = Data("POST /v1/chat/completions HTTP/1.1\r\nContent-Length: 20\r\n\r\nhello".utf8)
        #expect(try LocalAPIServer.parseRequest(incompleteBody) == nil)

        let hugeHeaders = Data(String(repeating: "A", count: 17_000).utf8)
        #expect(throws: LocalAPIHTTPError(status: 431, message: "The HTTP headers are too large.")) {
            try LocalAPIServer.parseRequest(hugeHeaders)
        }

        let hugeBody = Data("POST /v1/chat/completions HTTP/1.1\r\nContent-Length: 2000000\r\n\r\n".utf8)
        #expect(throws: LocalAPIHTTPError(status: 413, message: "The request body is invalid or exceeds 1 MB.")) {
            try LocalAPIServer.parseRequest(hugeBody)
        }

        let chunked = Data("POST /v1/chat/completions HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n".utf8)
        #expect(throws: LocalAPIHTTPError(status: 400, message: "Chunked request bodies are not supported.")) {
            try LocalAPIServer.parseRequest(chunked)
        }
    }

    @MainActor
    @Test("serves GET /v1/models, non-streaming (with omitted stream), and SSE streaming on loopback")
    func servesOpenAICompatibleLoopbackEndpoints() async throws {
        let server = LocalAPIServer()
        let modelID = UUID()
        let port = Int.random(in: 49_200...61_000)

        server.configure(
            modelProvider: {
                LocalAPIModel(id: modelID.uuidString, name: "Mock-MLX-Model")
            },
            completionProvider: { messages, _ in
                #expect(messages.first?.role == "system")
                return AsyncThrowingStream { continuation in
                    continuation.yield("Bonjour ")
                    continuation.yield("MLX !")
                    continuation.finish()
                }
            }
        )

        server.port = port
        server.start()
        defer { server.stop() }

        // Wait briefly for NWListener to reach .ready
        for _ in 0..<60 where !server.isRunning {
            try await Task.sleep(for: .milliseconds(40))
        }
        try #require(server.isRunning)
        let token = try #require(server.accessToken)
        let baseURL = URL(string: "http://127.0.0.1:\(port)")!

        // 1. Unauthorized check
        let unauthReq = URLRequest(url: baseURL.appendingPathComponent("v1/models"))
        let (_, unauthResp) = try await URLSession.shared.data(for: unauthReq)
        #expect((unauthResp as? HTTPURLResponse)?.statusCode == 401)

        // 2. GET /v1/models
        var modelsReq = URLRequest(url: baseURL.appendingPathComponent("v1/models"))
        modelsReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (modelsData, modelsResp) = try await URLSession.shared.data(for: modelsReq)
        #expect((modelsResp as? HTTPURLResponse)?.statusCode == 200)
        let modelsText = String(decoding: modelsData, as: UTF8.self)
        #expect(modelsText.contains(modelID.uuidString))

        // 3. POST /v1/chat/completions without explicit `stream` field (must default to non-streaming)
        var chatReq = URLRequest(url: baseURL.appendingPathComponent("v1/chat/completions"))
        chatReq.httpMethod = "POST"
        chatReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        chatReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        chatReq.httpBody = Data("""
        {"model":"\(modelID.uuidString)","messages":[{"role":"developer","content":"Sois bref."},{"role":"user","content":"Salut"}]}
        """.utf8)
        let (chatData, chatResp) = try await URLSession.shared.data(for: chatReq)
        #expect((chatResp as? HTTPURLResponse)?.statusCode == 200)
        let chatText = String(decoding: chatData, as: UTF8.self)
        #expect(chatText.contains("Bonjour MLX !"))

        // 4. POST /v1/chat/completions with stream: true (SSE)
        var streamReq = chatReq
        streamReq.httpBody = Data("""
        {"model":"\(modelID.uuidString)","stream":true,"messages":[{"role":"developer","content":"Sois bref."},{"role":"user","content":"Salut"}]}
        """.utf8)
        let (streamData, streamResp) = try await URLSession.shared.data(for: streamReq)
        #expect((streamResp as? HTTPURLResponse)?.statusCode == 200)
        let sse = String(decoding: streamData, as: UTF8.self)
        #expect(sse.contains("data: "))
        #expect(sse.contains("Bonjour "))
        #expect(sse.contains("data: [DONE]"))
    }

    @Test("rejects oversized single-chunk headers with CRLFCRLF and checks tokens in constant time")
    func enforcesHeaderCapWithTerminatorAndConstantTimeToken() throws {
        let oversizedWithTerminator = Data((String(repeating: "X", count: 16_500) + "\r\n\r\n").utf8)
        #expect(throws: LocalAPIHTTPError(status: 431, message: "The HTTP headers are too large.")) {
            try LocalAPIServer.parseRequest(oversizedWithTerminator)
        }

        #expect(LocalAPIServer.constantTimeEquals("secret-token-123", "secret-token-123"))
        #expect(!LocalAPIServer.constantTimeEquals("secret-token-123", "secret-token-124"))
        #expect(!LocalAPIServer.constantTimeEquals("secret-token-123", "secret"))
    }

    @MainActor
    @Test("emits SSE error without DONE on streaming failure and returns 502 on invalid JSON in json_object mode")
    func handlesStreamFailuresAndInvalidJSONMode() async throws {
        enum MockFailure: LocalizedError {
            case brokenEngine
            var errorDescription: String? { "Engine exploded mid-stream" }
        }

        let server = LocalAPIServer()
        let modelID = UUID()
        let port = Int.random(in: 49_200...61_000)

        server.configure(
            modelProvider: { LocalAPIModel(id: modelID.uuidString, name: "Mock-MLX") },
            completionProvider: { messages, _ in
                let last = messages.last?.content ?? ""
                return AsyncThrowingStream { continuation in
                    if last == "fail-stream" {
                        continuation.yield("Partial ")
                        continuation.finish(throwing: MockFailure.brokenEngine)
                    } else {
                        continuation.yield("not valid json at all")
                        continuation.finish()
                    }
                }
            }
        )

        server.port = port
        server.start()
        defer { server.stop() }

        for _ in 0..<60 where !server.isRunning {
            try await Task.sleep(for: .milliseconds(40))
        }
        try #require(server.isRunning)
        let token = try #require(server.accessToken)
        let baseURL = URL(string: "http://127.0.0.1:\(port)")!

        // 1. Streaming error must emit {"error":...} and must NOT emit data: [DONE] or finish_reason: "stop"
        var streamReq = URLRequest(url: baseURL.appendingPathComponent("v1/chat/completions"))
        streamReq.httpMethod = "POST"
        streamReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        streamReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        streamReq.httpBody = Data("""
        {"model":"\(modelID.uuidString)","stream":true,"messages":[{"role":"user","content":"fail-stream"}]}
        """.utf8)
        let (streamData, streamResp) = try await URLSession.shared.data(for: streamReq)
        #expect((streamResp as? HTTPURLResponse)?.statusCode == 200)
        let sse = String(decoding: streamData, as: UTF8.self)
        #expect(sse.contains("Partial "))
        #expect(sse.contains(#""error""#))
        #expect(sse.contains("Engine exploded mid-stream"))
        #expect(!sse.contains("data: [DONE]"))
        #expect(!sse.contains(#""finish_reason":"stop""#))

        // 2. Non-streaming json_object mode with invalid JSON must return 502 instead of 200
        var jsonReq = streamReq
        jsonReq.httpBody = Data("""
        {"model":"\(modelID.uuidString)","stream":false,"response_format":{"type":"json_object"},"messages":[{"role":"user","content":"bad-json"}]}
        """.utf8)
        let (_, jsonResp) = try await URLSession.shared.data(for: jsonReq)
        #expect((jsonResp as? HTTPURLResponse)?.statusCode == 502)

        // 3. GET /v1/health requires auth and reports model metadata
        let unauthHealth = URLRequest(url: baseURL.appendingPathComponent("v1/health"))
        let (_, unauthHealthResp) = try await URLSession.shared.data(for: unauthHealth)
        #expect((unauthHealthResp as? HTTPURLResponse)?.statusCode == 401)

        var healthReq = unauthHealth
        healthReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (healthData, healthResp) = try await URLSession.shared.data(for: healthReq)
        #expect((healthResp as? HTTPURLResponse)?.statusCode == 200)
        let healthObj = try #require(try JSONSerialization.jsonObject(with: healthData) as? [String: Any])
        #expect(healthObj["status"] as? String == "ok")
        #expect(healthObj["model_loaded"] as? Bool == true)
        #expect(healthObj["model_id"] as? String == modelID.uuidString)
    }

    @Test("rejects non-UTF-8 HTTP headers with 400 Bad Request")
    func invalidUTF8HTTPHeadersReturnBadRequest() throws {
        var raw = Data("GET /v1/health HTTP/1.1\r\nHost: 127.0.0.1\r\nX-Bad: ".utf8)
        raw.append(contentsOf: [0xFF, 0xFE, 0xFD])
        raw.append(Data("\r\n\r\n".utf8))

        #expect(throws: LocalAPIHTTPError(status: 400, message: "The HTTP headers are not valid UTF-8.")) {
            try LocalAPIServer.parseRequest(raw)
        }
    }
}
