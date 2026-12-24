import Foundation
import OSLog

extension LocalChatViewModel {
    func setActiveToolWorkspace(id: UUID?, name: String?) {
        activeToolWorkspaceID = id
        activeToolWorkspaceName = name
    }

    func refreshMCPTools() async {
        let servers: [LocalMCPServerConfiguration]
        do {
            servers = try await mcpClient.servers().filter(\.isEnabled)
        } catch {
            Self.logger.error("MCP server list unavailable: \(error.localizedDescription, privacy: .public)")
            servers = []
        }
        availableMCPServers = servers
        var collected: [LocalMCPToolDescriptor] = []
        for server in servers {
            do {
                collected.append(contentsOf: try await mcpClient.discoverTools(for: server))
            } catch {
                Self.logger.error("MCP tool discovery failed: \(error.localizedDescription, privacy: .private)")
            }
        }
        availableMCPTools = collected
    }

    /// Tools the model may call now: the MCP ones when turned on, plus Calendar and Reminders.
    var callableTools: [LocalMCPToolDescriptor] {
        var tools = isMCPToolsEnabled ? availableMCPTools : []
        if UserDefaults.standard.bool(forKey: AgendaTools.enabledKey) {
            tools += AgendaTools.descriptors()
        }
        return tools
    }

    func toolServer(id: UUID) -> LocalMCPServerConfiguration? {
        id == AgendaTools.serverID ? AgendaTools.server : availableMCPServers.first { $0.id == id }
    }

    func runTool(_ request: LocalMCPToolCallRequest, on server: LocalMCPServerConfiguration) async throws -> String {
        if server.id == AgendaTools.serverID {
            return try await AgendaTools.call(name: request.toolName, arguments: request.decodedArguments())
        }
        return try await mcpClient.callTool(
            name: request.toolName,
            arguments: request.decodedArguments(),
            on: server,
            userApproved: true
        )
    }

    func rejectPendingMCPToolCall() {
        if let approval = pendingMCPApproval,
           let idx = messages.firstIndex(where: { $0.id == approval.assistantMessageID }) {
            let cleaned = messages[idx].content
                .replacingOccurrences(of: #"<tool_call>[\s\S]*?</tool_call>"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            messages[idx].content = cleaned.isEmpty
                ? String(localized: "Tool execution was declined.")
                : cleaned
        }
        pendingMCPApproval = nil
    }

    func approvePendingMCPToolCall(settings: GenerationSettings = .default) async {
        guard let approval = pendingMCPApproval,
              approval.conversationID == conversationID,
              !isBusy
        else { return }
        guard operationState.begin(.generation) else { return }
        pendingMCPApproval = nil

        pendingIsThinking = false
        prefillProgress = nil
        errorMessage = nil

        defer {
            finishGeneration()
            publishWidgetSnapshot()
        }

        let toolResultText: String
        do {
            toolResultText = try await runTool(approval.request, on: approval.server)
        } catch {
            if approval.conversationID == conversationID {
                errorMessage = error.localizedDescription
            }
            return
        }

        guard approval.conversationID == conversationID, !stopRequested else {
            return
        }

        let assistantMessageID = approval.assistantMessageID
        if let idx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
            messages[idx].content = "<tool_result>\n\(toolResultText)\n</tool_result>\n\n"
            messages[idx].reasoningContent = nil
            messages[idx].generationMetrics = nil
        }

        do {
            let followUpPrompt = LocalToolCallParser.mcpToolResultPrompt(
                originalUserPrompt: approval.originalUserPrompt,
                toolName: approval.request.toolName,
                resultText: toolResultText
            )
            let stream = try await engine.streamResponse(to: followUpPrompt, settings: settings)
            try await consumeEngineStream(stream, for: assistantMessageID, expectedConversationID: approval.conversationID)
            if approval.conversationID == conversationID {
                _ = await saveCurrentConversationIfNeeded()
            }
        } catch is CancellationError {
            if approval.conversationID == conversationID, !stopRequested {
                errorMessage = localizedString("Generation was cancelled; any partial response may be incomplete.")
            }
        } catch {
            if approval.conversationID == conversationID {
                errorMessage = error.localizedDescription
            }
        }
    }
}
