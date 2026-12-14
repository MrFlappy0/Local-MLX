import Foundation
import Testing
@testable import Local_MLX

@Suite("Local API server")
struct LocalAPIServerTests {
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
}
