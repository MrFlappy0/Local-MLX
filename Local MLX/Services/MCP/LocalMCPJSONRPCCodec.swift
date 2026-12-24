import Foundation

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
