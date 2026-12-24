import Foundation
import Network
import Observation

/// Reading requests and writing responses, apart from the server's connections.
extension LocalAPIServer {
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

    nonisolated static func reasonPhrase(for status: Int) -> String {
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

    nonisolated static func send(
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

    nonisolated static func sendChunk(_ data: Data, on connection: NWConnection) async throws {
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
