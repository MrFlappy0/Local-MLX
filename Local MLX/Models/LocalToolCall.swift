import Foundation

nonisolated struct LocalToolCallRequest: Equatable, Sendable {
    let name: String
    let query: String
}

nonisolated enum LocalToolCallParser {
    private static let supportedToolNames: Set<String> = [
        "search_workspace",
        "search_documents",
    ]

    /// Extracts the first valid `<tool_call>...</tool_call>` JSON payload targeting a local document search tool.
    static func parse(_ responseText: String) -> LocalToolCallRequest? {
        let pattern = #"<tool_call>\s*([\s\S]*?)\s*</tool_call>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let nsRange = NSRange(responseText.startIndex..., in: responseText)
        for match in regex.matches(in: responseText, range: nsRange) {
            guard match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: responseText)
            else { continue }

            var payload = String(responseText[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if payload.hasPrefix("```") {
                payload = payload
                    .replacingOccurrences(of: #"^```[a-zA-Z0-9_-]*\s*"#, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #"\s*```$"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }

            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rawName = json["name"] as? String
            else {
                continue
            }

            let normalizedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard supportedToolNames.contains(normalizedName) else { continue }

            let arguments = json["arguments"] as? [String: Any]
            let rawQuery = (arguments?["query"] as? String) ?? (json["query"] as? String)
            let cleanedQuery = rawQuery?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !cleanedQuery.isEmpty else { continue }

            return LocalToolCallRequest(
                name: normalizedName,
                query: String(cleanedQuery.prefix(240))
            )
        }
        return nil
    }

    static func strippingToolCalls(from responseText: String) -> String {
        let stripped = responseText.replacingOccurrences(
            of: #"<tool_call>\s*[\s\S]*?\s*</tool_call>"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func toolSystemPrompt(workspaceName: String) -> String {
        """
        You have access to a local document workspace named "\(workspaceName)".
        When searching the user's local files would improve accuracy, emit a single tool call block and stop immediately:
        <tool_call>{"name":"search_workspace","arguments":{"query":"concise search keywords"}}</tool_call>
        Only emit <tool_call> when you need to look up local workspace documents. Otherwise answer directly.
        """
    }

    static func toolResultPrompt(
        originalUserPrompt: String,
        workspaceName: String,
        query: String,
        attachments: [DocumentAttachment]
    ) -> String {
        guard !attachments.isEmpty else {
            return """
            [Tool Result for search_workspace("\(query)") in "\(workspaceName)": No matching passages found.]
            Now answer the user's request directly and note if relevant files were missing:
            \(originalUserPrompt)
            """
        }

        let built = DocumentPromptBuilder.buildResult(
            prompt: """
            [Tool Result for search_workspace("\(query)") in "\(workspaceName)". Use these local excerpts to answer the user's request accurately and cite filenames.]
            User request: \(originalUserPrompt)
            """,
            attachments: attachments
        )
        return built.prompt
    }
}
