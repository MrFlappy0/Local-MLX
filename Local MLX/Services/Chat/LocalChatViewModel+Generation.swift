import Foundation

extension LocalChatViewModel {
    func send(
        _ prompt: String,
        attachments: [DocumentAttachment] = [],
        settings: GenerationSettings = .default
    ) async {
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        guard !isBusy else { return }
        guard loadedModelID != nil else {
            errorMessage = localizedString("Load a local model before sending a message.")
            return
        }

        errorMessage = nil
        modelLoadError = nil
        recordModelActivity()

        if needsEngineHistorySync {
            // Reserve the engine so the chat cannot change while its history is restored.
            guard operationState.beginReset(stoppingGeneration: false) else { return }
            defer { operationState.finishReset() }
            let restoringID = conversationID
            do {
                try await engine.restore(
                    history: messages,
                    instructions: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction
                )
                needsEngineHistorySync = false
            } catch {
                errorMessage = error.localizedDescription
                return
            }
            guard restoringID == conversationID else {
                needsEngineHistorySync = true
                return
            }
        }

        if conversationModelID == nil, messages.isEmpty {
            conversationModelID = loadedModelID
            conversationModelName = loadedModelName
        }

        let promptResult = DocumentPromptBuilder.buildResult(prompt: prompt, attachments: attachments)

        let userMessage = ChatMessage(
            id: UUID(),
            role: .user,
            content: prompt,
            modelPrompt: promptResult.prompt == prompt ? nil : promptResult.prompt,
            attachments: attachments.isEmpty ? nil : attachments,
            sourceSegments: promptResult.sourceSegments.isEmpty ? nil : promptResult.sourceSegments
        )
        messages.append(userMessage)
        #if os(iOS)
        IOSHaptics.impactLight()
        #endif
        await generateResponse(for: userMessage, settings: settings)
    }

    /// Replaces any user turn and branches the conversation by regenerating from that point.
    func editPrompt(
        messageID: UUID,
        newContent: String,
        attachments: [DocumentAttachment] = [],
        settings: GenerationSettings = .default
    ) async {
        let trimmed = newContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !isBusy,
              loadedModelID != nil,
              let userIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .user })
        else { return }

        guard operationState.beginReset(stoppingGeneration: false) else { return }
        let previousMessages = messages
        pendingMCPApproval = nil
        let previousUserMessage = messages[userIndex]
        let promptResult = DocumentPromptBuilder.buildResult(prompt: trimmed, attachments: attachments)
        let editedUserMessage = ChatMessage(
            id: previousUserMessage.id,
            role: .user,
            content: trimmed,
            modelPrompt: promptResult.prompt == trimmed ? nil : promptResult.prompt,
            attachments: attachments.isEmpty ? nil : attachments,
            sourceSegments: promptResult.sourceSegments.isEmpty ? nil : promptResult.sourceSegments
        )
        let historyBeforeUser = Array(messages.prefix(userIndex))
        messages = historyBeforeUser + [editedUserMessage]
        contextTokenCount = nil
        errorMessage = nil

        do {
            // Seed ChatSession strictly with turns before `userIndex` so the edited user prompt is not duplicated.
            try await engine.restore(history: historyBeforeUser, instructions: currentSystemInstruction)
            needsEngineHistorySync = false
            operationState.finishReset()
            await generateResponse(for: editedUserMessage, settings: settings, rollbackMessages: previousMessages)
        } catch {
            messages = previousMessages
            errorMessage = error.localizedDescription
            await restoreEngineHistoryAfterRollback(previousMessages)
            operationState.finishReset()
        }
    }

    /// Branches from any assistant turn, removing subsequent turns and regenerating that reply.
    func regenerateResponse(
        forAssistantMessageID messageID: UUID,
        settings: GenerationSettings = .default
    ) async {
        guard !isBusy,
              loadedModelID != nil,
              let assistantIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .assistant }),
              assistantIndex > 0,
              messages[assistantIndex - 1].role == .user
        else { return }

        guard operationState.beginReset(stoppingGeneration: false) else { return }
        let userIndex = assistantIndex - 1
        pendingMCPApproval = nil
        let targetUserMessage = messages[userIndex]
        let previousAssistant = messages[assistantIndex]
        let previousMessages = messages
        let historyBeforeUser = Array(messages.prefix(userIndex))

        let preservedVersions: [ChatMessageVersion]
        if let existing = previousAssistant.versions, !existing.isEmpty {
            preservedVersions = existing
        } else {
            preservedVersions = [
                ChatMessageVersion(
                    content: previousAssistant.content,
                    reasoningContent: previousAssistant.reasoningContent,
                    generationMetrics: previousAssistant.generationMetrics
                )
            ]
        }

        messages = Array(messages.prefix(assistantIndex))
        contextTokenCount = nil
        errorMessage = nil

        do {
            // Seed ChatSession strictly before `userIndex` so `targetUserMessage` is sent once.
            try await engine.restore(history: historyBeforeUser, instructions: currentSystemInstruction)
            needsEngineHistorySync = false
            operationState.finishReset()
            await generateResponse(
                for: targetUserMessage,
                settings: settings,
                existingVersions: preservedVersions,
                rollbackMessages: previousMessages
            )
        } catch {
            messages = previousMessages
            errorMessage = error.localizedDescription
            await restoreEngineHistoryAfterRollback(previousMessages)
            operationState.finishReset()
        }
    }

    /// Re-seeds the engine after a rollback. A failure is surfaced and the engine is flagged for
    /// resynchronization, so the next send rebuilds its context from `messages` instead of diverging.
    func restoreEngineHistoryAfterRollback(_ history: [ChatMessage]) async {
        do {
            try await engine.restore(history: history, instructions: currentSystemInstruction)
            needsEngineHistorySync = false
        } catch {
            needsEngineHistorySync = true
            let notice = localizedString("The conversation context could not be restored. It will be resynchronized before your next message.")
            errorMessage = [errorMessage, notice].compactMap { $0 }.joined(separator: "\n")
        }
    }

    /// Switches an assistant turn between previously generated branch versions (1/2, 2/2, etc.).
    func selectMessageVersion(messageID: UUID, index: Int) async {
        guard !isBusy,
              let messageIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .assistant }),
              let versions = messages[messageIndex].versions,
              versions.indices.contains(index)
        else { return }

        guard operationState.beginReset(stoppingGeneration: false) else { return }
        defer { operationState.finishReset() }

        let previousMessage = messages[messageIndex]
        let version = versions[index]
        messages[messageIndex].content = version.content
        messages[messageIndex].reasoningContent = version.reasoningContent
        messages[messageIndex].generationMetrics = version.generationMetrics
        messages[messageIndex].activeVersionIndex = index

        if loadedModelID != nil {
            do {
                try await engine.restore(history: messages, instructions: currentSystemInstruction)
                needsEngineHistorySync = false
            } catch {
                messages[messageIndex] = previousMessage
                errorMessage = error.localizedDescription
                return
            }
        } else {
            needsEngineHistorySync = true
        }
        _ = await saveCurrentConversationIfNeeded()
    }

    /// Rebuilds the session without the most recent assistant message and streams it again.
    func regenerateLatestResponse(settings: GenerationSettings = .default) async {
        guard let lastAssistant = messages.last(where: { $0.role == .assistant }),
              messages.last?.id == lastAssistant.id
        else { return }
        await regenerateResponse(forAssistantMessageID: lastAssistant.id, settings: settings)
    }

    private func generateResponse(
        for userMessage: ChatMessage,
        settings: GenerationSettings,
        existingVersions: [ChatMessageVersion]? = nil,
        rollbackMessages: [ChatMessage]? = nil
    ) async {
        guard !isBusy,
              operationState.begin(.generation)
        else { return }
        pendingIsThinking = false
        prefillProgress = nil
        liveTokensPerSecond = nil
        liveThroughputSamples = []
        liveGeneratedCharacters = 0
        streamFirstChunkAt = nil
        approximateTokenEvents = 0
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        contextTokenCount = nil
        pendingMCPApproval = nil

        let activeConversationID = conversationID
        let assistantMessageID = UUID()
        messages.append(
            ChatMessage(
                id: assistantMessageID,
                role: .assistant,
                content: "",
                modelName: loadedModelName
            )
        )

        // Persist the user's prompt before potentially lengthy model generation.
        _ = await saveCurrentConversationIfNeeded()


    #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.start(
            modelName: loadedModelName ?? "Local MLX",
            conversationTitle: currentConversationTitle,
            phase: .generating
        )
        #endif
        publishWidgetSnapshot()

        do {
            let effectiveInstruction = effectiveInstruction(for: settings)
            try await engine.setInstructions(effectiveInstruction.isEmpty ? nil : effectiveInstruction)
            let stream = try await engine.streamResponse(
                to: userMessage.modelPrompt ?? userMessage.content,
                settings: settings,
                images: loadedModelKind == .vision
                    ? (userMessage.attachments ?? []).compactMap(\.imageData)
                    : []
            )
            if stopRequested || activeConversationID != conversationID {
                await engine.stopGeneration()
            } else {
                try await consumeEngineStream(stream, for: assistantMessageID, expectedConversationID: conversationID)
            }
            try Task.checkCancellation()

            // Bounded multi-step agentic tool loop (up to 4 sequential Workspace RAG + MCP hops).
            for _ in 0..<4 {
                guard !stopRequested,
                      activeConversationID == conversationID,
                      let currentAssistant = message(withID: assistantMessageID)
                else { break }

                if let workspaceID = activeToolWorkspaceID,
                   let workspaceName = activeToolWorkspaceName,
                   let toolRequest = LocalToolCallParser.parse(currentAssistant.content) {
                    let retrieved = (try? await documentStore.retrievedAttachments(
                        in: workspaceID,
                        query: toolRequest.query,
                        maximumResults: 4
                    )) ?? []
                    guard !stopRequested, activeConversationID == conversationID else { break }
                    if !retrieved.isEmpty {
                        let built = DocumentPromptBuilder.buildResult(prompt: userMessage.content, attachments: retrieved)
                        if let userIdx = messages.firstIndex(where: { $0.id == userMessage.id }) {
                            let existingSegments = messages[userIdx].sourceSegments ?? []
                            messages[userIdx].sourceSegments = existingSegments + built.sourceSegments
                        }
                    }

                    if let idx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
                        messages[idx].content = ""
                        messages[idx].reasoningContent = nil
                        messages[idx].generationMetrics = nil
                    }

                    let followUpPrompt = LocalToolCallParser.toolResultPrompt(
                        originalUserPrompt: userMessage.content,
                        workspaceName: workspaceName,
                        query: toolRequest.query,
                        attachments: retrieved
                    )
                    let toolStream = try await engine.streamResponse(to: followUpPrompt, settings: settings)
                    try await consumeEngineStream(toolStream, for: assistantMessageID, expectedConversationID: conversationID)
                    try Task.checkCancellation()
                } else if isMCPToolsEnabled,
                          !availableMCPTools.isEmpty,
                          let mcpRequest = LocalToolCallParser.parseMCPCall(currentAssistant.content, availableTools: availableMCPTools),
                          let descriptor = availableMCPTools.first(where: { $0.name == mcpRequest.toolName }),
                          let server = availableMCPServers.first(where: { $0.id == descriptor.serverID }) {
                    let approval = PendingMCPToolApproval(
                        conversationID: activeConversationID,
                        assistantMessageID: assistantMessageID,
                        originalUserPrompt: userMessage.content,
                        request: mcpRequest,
                        server: server,
                        descriptor: descriptor
                    )
                    if !descriptor.requiresExplicitConfirmation {
                        let toolResultText = try await mcpClient.callTool(
                            name: mcpRequest.toolName,
                            arguments: mcpRequest.decodedArguments(),
                            on: server,
                            userApproved: true
                        )
                        guard !stopRequested, activeConversationID == conversationID else { break }
                        if let idx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
                            messages[idx].content = "<tool_result>\n\(toolResultText)\n</tool_result>\n\n"
                            messages[idx].reasoningContent = nil
                            messages[idx].generationMetrics = nil
                        }
                        let followUpPrompt = LocalToolCallParser.mcpToolResultPrompt(
                            originalUserPrompt: userMessage.content,
                            toolName: mcpRequest.toolName,
                            resultText: toolResultText
                        )
                        let mcpStream = try await engine.streamResponse(to: followUpPrompt, settings: settings)
                        try await consumeEngineStream(mcpStream, for: assistantMessageID, expectedConversationID: activeConversationID)
                        try Task.checkCancellation()
                    } else {
                        pendingMCPApproval = approval
                        break
                    }
                } else {
                    break
                }
            }

            if activeConversationID == conversationID,
               let assistantMessage = message(withID: assistantMessageID),
               assistantMessage.content.isEmpty,
               (assistantMessage.reasoningContent ?? "").isEmpty {
                removeMessage(withID: assistantMessageID)
                errorMessage = localizedString("The model returned no response text.")
            }
        } catch is CancellationError {
            if activeConversationID == conversationID {
                removeEmptyAssistantMessage(withID: assistantMessageID)
                if !stopRequested {
                    errorMessage = String(
                        localized: "Generation was cancelled; any partial response may be incomplete."
                    )
                }
            }
        } catch {
            if activeConversationID == conversationID {
                removeEmptyAssistantMessage(withID: assistantMessageID)
                errorMessage = error.localizedDescription
            }
        }

        // Also after Stop or an error: a partial reply must not replace the earlier versions.
        if activeConversationID == conversationID,
           var versions = existingVersions,
           let assistantIdx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
            let latest = messages[assistantIdx]
            versions.append(ChatMessageVersion(
                content: latest.content,
                reasoningContent: latest.reasoningContent,
                generationMetrics: latest.generationMetrics
            ))
            messages[assistantIdx].versions = versions
            messages[assistantIdx].activeVersionIndex = versions.count - 1
        }

        operationState.setThinking(false)
        pendingIsThinking = false
        prefillProgress = nil

        await finishPendingGenerationSave()
        if let rollbackMessages,
           activeConversationID == conversationID,
           message(withID: assistantMessageID) == nil {
            messages = rollbackMessages
            needsEngineHistorySync = true
        }
        let finalMessage = message(withID: assistantMessageID)
        let finalChars = finalMessage?.content.count ?? liveGeneratedCharacters
        let finalTPS = finalMessage?.generationMetrics?.tokensPerSecond ?? liveTokensPerSecond

        _ = await saveCurrentConversationIfNeeded(isFinalSave: true)
        finishGeneration()
        // Only a new prompt can name a chat. The task runs on its own so generation is never held back.
        if rollbackMessages == nil {
            Task { [weak self] in
                await self?.applyAutomaticTitle(to: activeConversationID)
            }
        }
        await refreshMemorySnapshot()

        #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.finish(
            generatedCharacters: finalChars,
            tokensPerSecond: finalTPS,
            conversationTitle: currentConversationTitle
        )
        #endif
        publishWidgetSnapshot()

        await loadPendingModelIfPossible()
        recordModelActivity()
    }

    /// Cancels generation while preserving the conversation and any partial text.
    func stopGeneration() async {
        guard isGenerating else { return }
        stopRequested = true
        await engine.stopGeneration()
        await waitForGenerationToFinish()
    }

    /// Conversation instructions followed by the addenda of the active skills and tools.
    private func effectiveInstruction(for settings: GenerationSettings) -> String {
        var sections = [currentSystemInstruction, skillContextBudget().addendumText]
        if let workspaceName = activeToolWorkspaceName, activeToolWorkspaceID != nil {
            sections.append(LocalToolCallParser.toolSystemPrompt(workspaceName: workspaceName))
        }
        if isMCPToolsEnabled && !availableMCPTools.isEmpty {
            sections.append(LocalToolCallParser.mcpToolSystemPrompt(tools: availableMCPTools))
        }
        if settings.jsonModeEnabled {
            if !settings.jsonSchema.isEmpty {
                sections.append("Respond ONLY with valid JSON matching this JSON Schema (no markdown fences, no commentary):\n\(settings.jsonSchema)")
            } else {
                sections.append("Respond ONLY with a single valid JSON object (no markdown fences, no commentary).")
            }
        }
        return sections.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}
