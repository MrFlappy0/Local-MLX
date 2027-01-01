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
                    history: engineHistory(messages),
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
        errorMessage = nil
        guard await restoreBranch(historyBeforeUser, of: previousMessages) else { return }
        messages = historyBeforeUser + [editedUserMessage]
        contextTokenCount = nil
        await generateResponse(for: editedUserMessage, settings: settings, rollbackMessages: previousMessages)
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

        errorMessage = nil
        guard await restoreBranch(historyBeforeUser, of: previousMessages) else { return }
        messages = Array(previousMessages.prefix(assistantIndex))
        contextTokenCount = nil
        await generateResponse(
            for: targetUserMessage,
            settings: settings,
            existingVersions: preservedVersions,
            rollbackMessages: previousMessages
        )
    }

    /// Seeds the engine with the turns before the prompt about to be answered again, and ends the
    /// reservation. Returns false when that failed or another chat was opened meanwhile: nothing
    /// of the current chat must change then.
    private func restoreBranch(_ history: [ChatMessage], of previousMessages: [ChatMessage]) async -> Bool {
        let restoringID = conversationID
        defer { operationState.finishReset() }
        do {
            try await engine.restore(history: engineHistory(history), instructions: currentSystemInstruction)
        } catch {
            guard restoringID == conversationID else {
                needsEngineHistorySync = true
                return false
            }
            errorMessage = error.localizedDescription
            await restoreEngineHistoryAfterRollback(previousMessages)
            return false
        }
        guard restoringID == conversationID else {
            needsEngineHistorySync = true
            return false
        }
        needsEngineHistorySync = false
        return true
    }

    /// Re-seeds the engine after a rollback. A failure is surfaced and the engine is flagged for
    /// resynchronization, so the next send rebuilds its context from `messages` instead of diverging.
    func restoreEngineHistoryAfterRollback(_ history: [ChatMessage]) async {
        do {
            try await engine.restore(history: engineHistory(history), instructions: currentSystemInstruction)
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
            let restoringID = conversationID
            do {
                try await engine.restore(history: engineHistory(messages), instructions: currentSystemInstruction)
                guard restoringID == conversationID else {
                    needsEngineHistorySync = true
                    return
                }
                needsEngineHistorySync = false
            } catch {
                guard restoringID == conversationID else {
                    needsEngineHistorySync = true
                    return
                }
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

        // Fixed now: the chat can be moved, left or deleted while it is answered.
        let memoryProject = ownMemoryProject
        let chatProject = pendingProjectName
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


        generationActivity.startReply(
            modelName: loadedModelName ?? "Local MLX",
            conversationTitle: currentConversationTitle
        )
        publishWidgetSnapshot()

        do {
            let userMessage = try await addingWebResults(to: userMessage, settings: settings)
            await refreshMemories()
            let effectiveInstruction = effectiveInstruction(for: settings, message: userMessage.content)
            try await compactContextIfNeeded(before: userMessage, instructions: effectiveInstruction, settings: settings)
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

            try await runToolLoop(
                for: assistantMessageID,
                userMessageID: userMessage.id,
                userPrompt: userMessage.content,
                settings: settings,
                conversationID: activeConversationID
            )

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
            persistedState = nil
        }
        let finalMessage = message(withID: assistantMessageID)
        let finalChars = finalMessage?.content.count ?? liveGeneratedCharacters
        let finalTPS = finalMessage?.generationMetrics?.tokensPerSecond ?? liveTokensPerSecond

        // Only a new prompt can name a chat.
        await finishTurn(
            conversationID: activeConversationID,
            newPrompt: rollbackMessages == nil ? userMessage.content : nil,
            ownMemoryProject: memoryProject,
            chatProject: chatProject,
            generatedCharacters: finalChars,
            tokensPerSecond: finalTPS
        )
    }

    /// The model is offered the search tool when the user allows it and nothing else decides:
    /// the globe searches every time, and a private chat only searches when asked to.
    var offersWebSearchTool: Bool {
        automaticWebSearch() && agentProfile().allows(.webSearch)
            && !isWebSearchEnabled && !isPrivateChat && !isAppleModelLoaded
    }

    /// The open workspace, when the assistant may read it on its own.
    var callableWorkspace: (id: UUID, name: String)? {
        guard agentProfile().allows(.documents), let id = activeToolWorkspaceID,
              let name = activeToolWorkspaceName
        else { return nil }
        return (id, name)
    }

    /// Searches the web for a prompt that has no results yet, and keeps them with it.
    /// A failed search is reported and the reply goes on without the web.
    private func addingWebResults(
        to userMessage: ChatMessage,
        settings: GenerationSettings
    ) async throws -> ChatMessage {
        guard isWebSearchEnabled, !stopRequested, userMessage.webSources == nil,
              let index = messages.firstIndex(where: { $0.id == userMessage.id })
        else { return userMessage }

        let previousMessages = messages[..<index].filter { $0.role == .user }.map(\.content)
        // A first message has nothing to follow up on, and a linked page is read without a search.
        var rewritten: String?
        if !previousMessages.isEmpty, WebSearchPrompt.links(in: userMessage.content).isEmpty {
            rewritten = try await rewrittenWebQuery(
                for: userMessage.content,
                previousMessages: previousMessages,
                settings: settings
            )
        }
        let query = rewritten ?? WebSearchPrompt.query(for: userMessage.content, previousMessages: previousMessages)
        return try await searchWeb(for: query, of: userMessage.id) ?? userMessage
    }

    /// The search words of a follow-up, written on this device by the model in use, beside the
    /// chat. Nil when it cannot write usable ones.
    private func rewrittenWebQuery(
        for message: String,
        previousMessages: [String],
        settings: GenerationSettings
    ) async throws -> String? {
        let prompt = WebSearchPrompt.rewritePrompt(for: message, previousMessages: previousMessages)
        let task: Task<String, Error>
        if isAppleModelLoaded {
            let respond = TextSummarizer.onDevice.respond
            task = Task { try await respond(prompt) }
        } else {
            var options = settings
            options.temperature = 0
            options.maxOutputTokens = WebSearchPrompt.maximumRewriteTokens
            options.enableThinking = false
            options.stopSequences = []
            let engine = engine
            task = Task { [options] in
                let stream = try await engine.streamExternalCompletionEvents(
                    messages: [LocalAPIMessage(role: "user", content: prompt)],
                    settings: options
                )
                var reply = ""
                do {
                    for try await event in stream {
                        switch event {
                        case .text(let part):
                            reply += part
                        case .completed(let finishReason, _, _):
                            // A reply cut short is not a query.
                            if finishReason == "length" { reply = "" }
                        }
                    }
                    try Task.checkCancellation()
                } catch {
                    await engine.stopExternalGeneration()
                    throw error
                }
                await engine.stopExternalGeneration()
                return reply
            }
        }
        queryRewriteTask = task
        isSearchingWeb = true
        defer {
            isSearchingWeb = false
            queryRewriteTask = nil
        }

        do {
            let reply = try await task.value
            if stopRequested { throw CancellationError() }
            return WebSearchPrompt.rewrittenQuery(from: reply)
        } catch {
            if stopRequested || task.isCancelled { throw CancellationError() }
            return nil
        }
    }

    /// Reads the pages the prompt links to, or else searches for `query`. Returns the prompt with
    /// the results the model is to be given, or nil when there are none.
    func searchWeb(for query: String, of userMessageID: UUID) async throws -> ChatMessage? {
        guard let userMessage = message(withID: userMessageID) else { return nil }
        let languageCode = WebSearchPrompt.languageCode(
            of: userMessage.content,
            fallback: Locale.current.language.languageCode?.identifier ?? "en"
        )
        let links = WebSearchPrompt.links(in: userMessage.content)
        let task = Task { [webSearch] in
            // A linked page is read directly; without one, or if none can be read, search.
            let linked = links.isEmpty ? [] : await webSearch.read(links)
            try Task.checkCancellation()
            return linked.isEmpty ? try await webSearch.search(query, languageCode: languageCode) : linked
        }
        webSearchTask = task
        isSearchingWeb = true
        defer {
            isSearchingWeb = false
            webSearchTask = nil
        }

        let results: [WebSearchResult]
        do {
            results = try await task.value
        } catch {
            if stopRequested || task.isCancelled { throw CancellationError() }
            errorMessage = localizedString("Web search failed, so this reply was written without it: \(error.localizedDescription)")
            return nil
        }
        if stopRequested { throw CancellationError() }
        guard let index = messages.firstIndex(where: { $0.id == userMessageID }) else { return nil }
        messages[index].modelPrompt = WebSearchPrompt.prompt(
            basePrompt: userMessage.modelPrompt ?? userMessage.content,
            results: results
        )
        messages[index].webSources = WebSearchPrompt.sources(given: results)
        // Nothing was searched for when the linked pages were read.
        messages[index].webQuery = results.allSatisfy { links.contains($0.source.url) } ? nil : query
        _ = await saveCurrentConversationIfNeeded()
        return message(withID: userMessageID)
    }

    /// Saves the finished reply and brings every observer up to date.
    func finishTurn(
        conversationID activeConversationID: UUID,
        newPrompt: String?,
        ownMemoryProject: String?,
        chatProject: String? = nil,
        generatedCharacters: Int,
        tokensPerSecond: Double?
    ) async {
        // Read before suspending: the chat may have been left by the time this turn ends.
        let isPrivate = isPrivateChat
        _ = await saveCurrentConversationIfNeeded(isFinalSave: true)
        finishGeneration()
        // The task runs on its own so generation is never held back.
        if let newPrompt, !isPrivate {
            Task { [weak self] in
                await self?.applyAutomaticTitle(to: activeConversationID)
                await self?.exportConversationIfRequested(id: activeConversationID)
                await self?.captureMemory(
                    from: newPrompt, ownMemoryProject: ownMemoryProject, chatProject: chatProject
                )
            }
        }
        await refreshMemorySnapshot()

        generationActivity.finish(
            generatedCharacters: generatedCharacters,
            tokensPerSecond: tokensPerSecond,
            conversationTitle: currentConversationTitle
        )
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
    private func effectiveInstruction(for settings: GenerationSettings, message: String) -> String {
        memoriesUsed = isPrivateChat ? [] : MemoryRanker.select(memories, for: message)
        var sections = [agentProfile().addendum, currentSystemInstruction, skillContextBudget().addendumText]
        if repliesAreSpoken {
            sections.append(SpokenReplyStyle.instruction)
        }
        sections.append(MemoryExtractor.addendum(for: memoriesUsed))
        if offersWebSearchTool {
            sections.append(LocalToolCallParser.webSearchSystemPrompt())
        }
        if let workspace = callableWorkspace {
            sections.append(LocalToolCallParser.toolSystemPrompt(workspaceName: workspace.name))
        }
        let tools = callableTools
        if !tools.isEmpty {
            sections.append(LocalToolCallParser.mcpToolSystemPrompt(tools: tools))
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
