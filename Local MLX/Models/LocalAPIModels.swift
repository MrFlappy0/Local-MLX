import Foundation

nonisolated enum LocalAPIIntegrationPreset: String, CaseIterable, Identifiable, Sendable {
    case continueDev
    case cursor
    case zed
    case claudeCode
    case curl

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .continueDev: "Continue"
        case .cursor: "Cursor"
        case .zed: "Zed"
        case .claudeCode: "Claude Code"
        case .curl: "cURL"
        }
    }

    var symbol: String {
        switch self {
        case .continueDev: "terminal"
        case .cursor: "cursorarrow.rays"
        case .zed: "bolt.horizontal"
        case .claudeCode: "chevron.left.forwardslash.chevron.right"
        case .curl: "apple.terminal"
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
        case .curl:
            return """
            curl "\(baseURL)/chat/completions" \\
              -H "Authorization: Bearer \(safeToken)" \\
              -H "Content-Type: application/json" \\
              -d '{"model":"\(safeModel)","messages":[{"role":"user","content":"Hello Local MLX"}]}'
            """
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

nonisolated enum LocalAPIJSONValue: Encodable, Decodable, Sendable, Equatable {
    case object([String: LocalAPIJSONValue])
    case array([LocalAPIJSONValue])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let dict = try? container.decode([String: LocalAPIJSONValue].self) {
            self = .object(dict)
        } else if let arr = try? container.decode([LocalAPIJSONValue].self) {
            self = .array(arr)
        } else if let str = try? container.decode(String.self) {
            self = .string(str)
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let num = try? container.decode(Double.self) {
            self = .number(num)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .object(let dict): try container.encode(dict)
        case .array(let arr): try container.encode(arr)
        case .string(let str): try container.encode(str)
        case .number(let num): try container.encode(num)
        case .bool(let bool): try container.encode(bool)
        case .null: try container.encodeNil()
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
        if let rawValue = try container.decodeIfPresent(LocalAPIJSONValue.self, forKey: .jsonSchema) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(rawValue),
               let text = String(data: data, encoding: .utf8) {
                self.schemaSummary = text
            } else {
                self.schemaSummary = ""
            }
        } else {
            self.schemaSummary = ""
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

nonisolated struct LocalAPIModelsResponse: Encodable, Sendable {
    let object: String
    let data: [LocalAPIModelResponse]
}

nonisolated struct LocalAPIModelResponse: Encodable, Sendable {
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

nonisolated struct LocalAPIUsage: Encodable, Equatable, Sendable {
    let promptTokens: Int
    let completionTokens: Int
    let totalTokens: Int

    private enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }
}

nonisolated struct LocalAPICompletionResponse: Encodable, Sendable {
    let id: String
    let object: String
    let created: Int
    let model: String
    let choices: [LocalAPICompletionChoice]
    let usage: LocalAPIUsage?

    init(
        id: String,
        object: String,
        created: Int,
        model: String,
        choices: [LocalAPICompletionChoice],
        usage: LocalAPIUsage? = nil
    ) {
        self.id = id
        self.object = object
        self.created = created
        self.model = model
        self.choices = choices
        self.usage = usage
    }
}

nonisolated struct LocalAPICompletionChoice: Encodable, Sendable {
    let index: Int
    let message: LocalAPIMessage
    let finishReason: String

    private enum CodingKeys: String, CodingKey {
        case index
        case message
        case finishReason = "finish_reason"
    }
}

nonisolated struct LocalAPIStreamChunk: Encodable, Sendable {
    let id: String
    let object: String
    let created: Int
    let model: String
    let choices: [LocalAPIStreamChoice]
    let usage: LocalAPIUsage?

    init(
        id: String,
        object: String,
        created: Int,
        model: String,
        choices: [LocalAPIStreamChoice],
        usage: LocalAPIUsage? = nil
    ) {
        self.id = id
        self.object = object
        self.created = created
        self.model = model
        self.choices = choices
        self.usage = usage
    }
}

nonisolated struct LocalAPIStreamChoice: Encodable, Sendable {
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
