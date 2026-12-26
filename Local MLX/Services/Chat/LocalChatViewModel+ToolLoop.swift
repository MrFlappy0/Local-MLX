import Foundation

/// The single tool loop of a turn, used by a new reply and by a tool the user has just approved.
extension LocalChatViewModel {
    static let maximumToolHops = 4

    /// Runs the tool calls the reply asks for, up to `maximumToolHops`. Stops at a call needing approval.
    ///
    /// - Parameter parsedPrefix: text already in the reply that came from a tool. It is never parsed,
    ///   so a tool result cannot trigger another call.
    func runToolLoop(
        for assistantMessageID: UUID,
        userMessageID: UUID?,
        userPrompt: String,
        settings: GenerationSettings,
        conversationID activeConversationID: UUID,
        parsedPrefix: String = "",
        hops: Int = LocalChatViewModel.maximumToolHops
    ) async throws {
        var parsedPrefix = parsedPrefix
        for hop in 0..<max(hops, 0) {
            guard !stopRequested,
                  activeConversationID == conversationID,
                  let reply = message(withID: assistantMessageID)
            else { return }
            let written = String(reply.content.dropFirst(reply.content.hasPrefix(parsedPrefix) ? parsedPrefix.count : 0))

            if let workspaceID = activeToolWorkspaceID,
               let workspaceName = activeToolWorkspaceName,
               let request = LocalToolCallParser.parse(written) {
                let retrieved = (try? await documentStore.retrievedAttachments(
                    in: workspaceID,
                    query: request.query,
                    maximumResults: 4
                )) ?? []
                guard !stopRequested, activeConversationID == conversationID else { return }
                if !retrieved.isEmpty, let index = messages.firstIndex(where: { $0.id == userMessageID }) {
                    let built = DocumentPromptBuilder.buildResult(prompt: userPrompt, attachments: retrieved)
                    messages[index].sourceSegments = (messages[index].sourceSegments ?? []) + built.sourceSegments
                }
                replaceReply(assistantMessageID, with: "")
                parsedPrefix = ""
                try await streamFollowUp(
                    LocalToolCallParser.toolResultPrompt(
                        originalUserPrompt: userPrompt,
                        workspaceName: workspaceName,
                        query: request.query,
                        attachments: retrieved
                    ),
                    into: assistantMessageID,
                    settings: settings,
                    conversationID: activeConversationID
                )
                continue
            }

            // Only the model's first words may search: nothing a document or a tool returned can
            // then send words to the web.
            if hop == 0, parsedPrefix.isEmpty, hops == Self.maximumToolHops, offersWebSearchTool,
               let userMessageID, message(withID: userMessageID)?.webSources == nil,
               let request = LocalToolCallParser.parse(written, names: [LocalToolCallParser.webSearchToolName]) {
                replaceReply(assistantMessageID, with: "")
                let searched = try await searchWeb(for: request.query, of: userMessageID)
                guard !stopRequested, activeConversationID == conversationID else { return }
                try await streamFollowUp(
                    searched?.modelPrompt ?? LocalToolCallParser.webSearchFailedPrompt(userPrompt),
                    into: assistantMessageID,
                    settings: settings,
                    conversationID: activeConversationID
                )
                // Pages are untrusted: what is written after reading them starts no further tool.
                removeToolCalls(assistantMessageID)
                return
            }

            let tools = callableTools
            guard let request = LocalToolCallParser.parseMCPCall(written, availableTools: tools),
                  let descriptor = tools.first(where: {
                      $0.name == request.toolName && $0.serverID == request.serverID
                  }),
                  let server = toolServer(id: descriptor.serverID)
            else { return }

            guard !descriptor.requiresExplicitConfirmation else {
                pendingMCPApproval = PendingMCPToolApproval(
                    conversationID: activeConversationID,
                    assistantMessageID: assistantMessageID,
                    originalUserPrompt: userPrompt,
                    request: request,
                    server: server,
                    descriptor: descriptor
                )
                return
            }
            let result = try await runTool(request, on: server)
            guard !stopRequested, activeConversationID == conversationID else { return }
            parsedPrefix = try await answer(
                toolResult: result,
                of: request,
                into: assistantMessageID,
                userPrompt: userPrompt,
                settings: settings,
                conversationID: activeConversationID
            )
        }
    }

    /// Shows a tool result in the reply and streams the model's answer after it. Returns the shown result.
    func answer(
        toolResult: String,
        of request: LocalMCPToolCallRequest,
        into assistantMessageID: UUID,
        userPrompt: String,
        settings: GenerationSettings,
        conversationID activeConversationID: UUID
    ) async throws -> String {
        // Tool output is untrusted: its markup must not read as a call, now or in later turns.
        let safeResult = LocalToolCallParser.neutralizingToolMarkup(toolResult)
        let shown = "<tool_result>\n\(safeResult)\n</tool_result>\n\n"
        replaceReply(assistantMessageID, with: shown)
        try await streamFollowUp(
            LocalToolCallParser.mcpToolResultPrompt(
                originalUserPrompt: userPrompt,
                toolName: request.toolName,
                resultText: safeResult
            ),
            into: assistantMessageID,
            settings: settings,
            conversationID: activeConversationID
        )
        return shown
    }

    private func streamFollowUp(
        _ prompt: String,
        into assistantMessageID: UUID,
        settings: GenerationSettings,
        conversationID activeConversationID: UUID
    ) async throws {
        let stream = try await engine.streamResponse(to: prompt, settings: settings)
        try await consumeEngineStream(stream, for: assistantMessageID, expectedConversationID: activeConversationID)
        try Task.checkCancellation()
    }

    private func removeToolCalls(_ assistantMessageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == assistantMessageID }),
              messages[index].content.contains("<tool_call>")
        else { return }
        messages[index].content = LocalToolCallParser.strippingToolCalls(from: messages[index].content)
    }

    private func replaceReply(_ assistantMessageID: UUID, with content: String) {
        guard let index = messages.firstIndex(where: { $0.id == assistantMessageID }) else { return }
        messages[index].content = content
        messages[index].reasoningContent = nil
        messages[index].generationMetrics = nil
    }
}
