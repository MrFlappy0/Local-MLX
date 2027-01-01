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
        // All at once: a server that is slow to start must not delay the others.
        let logger = Self.logger
        let found = await withTaskGroup(of: (Int, Result<[LocalMCPToolDescriptor], Error>).self) { [mcpClient] group in
            for (index, server) in servers.enumerated() {
                group.addTask {
                    do {
                        return (index, .success(try await mcpClient.discoverTools(for: server)))
                    } catch {
                        logger.error("MCP tool discovery failed: \(error.localizedDescription, privacy: .private)")
                        return (index, .failure(error))
                    }
                }
            }
            var byServer: [Int: Result<[LocalMCPToolDescriptor], Error>] = [:]
            for await (index, result) in group {
                byServer[index] = result
            }
            return byServer
        }
        availableMCPTools = LocalMCPToolDescriptor.distinguished(
            servers.indices.flatMap { (try? found[$0]?.get()) ?? [] }
        )
        unansweredMCPServers = servers.indices.compactMap { index in
            guard case .failure(let error)? = found[index] else { return nil }
            return "\(servers[index].name): \(error.localizedDescription)"
        }
    }

    /// Tools the model may call now: the MCP ones when turned on, plus Calendar and Reminders.
    var callableTools: [LocalMCPToolDescriptor] {
        let profile = agentProfile()
        var tools = isMCPToolsEnabled && profile.allows(.mcp) ? availableMCPTools : []
        if UserDefaults.standard.bool(forKey: AgendaTools.enabledKey), profile.allows(.agenda) {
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
        // Check before running the tool: a tool that changes something must not run without an answer to follow.
        guard loadedModelID != nil else {
            errorMessage = localizedString("Load a local model before sending a message.")
            return
        }
        guard operationState.begin(.generation) else { return }
        pendingMCPApproval = nil

        pendingIsThinking = false
        prefillProgress = nil
        errorMessage = nil
        autoUnloadTask?.cancel()
        autoUnloadTask = nil

        let assistantMessageID = approval.assistantMessageID
        do {
            let result = try await runTool(approval.request, on: approval.server)
            if approval.conversationID == conversationID, !stopRequested {
                let shown = try await answer(
                    toolResult: result,
                    of: approval.request,
                    into: assistantMessageID,
                    userPrompt: approval.originalUserPrompt,
                    settings: settings,
                    conversationID: approval.conversationID
                )
                try await runToolLoop(
                    for: assistantMessageID,
                    userMessageID: messages.last(where: { $0.role == .user })?.id,
                    userPrompt: approval.originalUserPrompt,
                    settings: settings,
                    conversationID: approval.conversationID,
                    parsedPrefix: shown,
                    hops: Self.maximumToolHops - 1
                )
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

        operationState.setThinking(false)
        pendingIsThinking = false
        prefillProgress = nil
        await finishPendingGenerationSave()
        let reply = message(withID: assistantMessageID)
        await finishTurn(
            conversationID: approval.conversationID,
            newPrompt: nil,
            ownMemoryProject: nil,
            generatedCharacters: reply?.content.count ?? 0,
            tokensPerSecond: reply?.generationMetrics?.tokensPerSecond
        )
    }
}
