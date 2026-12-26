import Foundation

extension LocalChatViewModel {
    func refreshRecentConversations() async {
        do {
            recentConversations = try await conversationStore.list().conversations
            publishWidgetSnapshot()
        } catch {
            // Keep existing list on transient read issues
        }
    }

    /// Returns an in-memory snapshot of the current conversation without forcing a disk read.
    func currentConversationSnapshot() -> LocalConversation? {
        guard !messages.isEmpty else { return nil }
        let title = currentConversationTitle == LocalConversation.untitledTitle
            ? LocalConversation.suggestedTitle(from: messages)
            : currentConversationTitle
        return LocalConversation(
            id: conversationID,
            title: title,
            createdAt: conversationCreatedAt,
            updatedAt: .now,
            modelID: conversationModelID ?? loadedModelID,
            modelName: conversationModelName ?? loadedModelName,
            systemInstruction: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction,
            activeSkillIDs: activeSkillIDs.isEmpty ? nil : activeSkillIDs,
            messages: messages
        )
    }

    /// Updates instructions for this conversation and the active MLX session.
    func updateSystemInstruction(_ instruction: String) async {
        guard !isBusy else { return }
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 8_000 else {
            errorMessage = localizedString("Conversation instructions must be 8,000 characters or fewer.")
            return
        }

        if loadedModelID != nil {
            do {
                try await engine.setInstructions(trimmed.isEmpty ? nil : trimmed)
                needsEngineHistorySync = false
            } catch {
                errorMessage = error.localizedDescription
                return
            }
            contextTokenCount = nil
        } else {
            needsEngineHistorySync = true
        }
        currentSystemInstruction = trimmed
        _ = await saveCurrentConversationIfNeeded()
    }

    /// Deletes a conversation from local history and resets the active chat if it was open.
    func deleteConversation(_ conversation: ConversationSummary) async {
        do {
            // Drop the open transcript first: saving it later would bring the deleted chat back.
            if conversation.id == conversationID {
                await newConversation(discardingCurrent: true)
            }
            let updatedSnapshot = try await conversationStore.delete(id: conversation.id)
            recentConversations = updatedSnapshot.conversations
            var syncError: String?
            if let onConversationDeleted {
                do {
                    try await onConversationDeleted(conversation.id)
                } catch {
                    syncError = String(
                        localized: "The conversation was deleted on this device, but its deletion could not be synced to iCloud: \(error.localizedDescription)"
                    )
                }
            }
            publishWidgetSnapshot()
            if let syncError {
                errorMessage = syncError
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Renames a conversation in local history and updates the active title if needed.
    func renameConversation(_ conversation: ConversationSummary, to newTitle: String) async {
        await applyStoreUpdate {
            let updated = try await conversationStore.rename(id: conversation.id, to: newTitle)
            if updated.id == conversationID {
                currentConversationTitle = updated.title
            }
            return updated
        }
    }

    func togglePin(for conversation: ConversationSummary) async {
        await applyStoreUpdate {
            try await conversationStore.setPinned(!conversation.pinned, id: conversation.id)
        }
    }

    func setProjectName(_ projectName: String?, for conversation: ConversationSummary) async {
        await applyStoreUpdate {
            try await conversationStore.setProjectName(projectName, id: conversation.id)
        }
    }

    /// Assigns a project and, if the project has an instruction and the chat has none, applies it.
    func assignProject(_ projectName: String?, instruction: String, for conversation: ConversationSummary) async {
        let name = projectName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let errorBeforeAssign = errorMessage
        await setProjectName(projectName, for: conversation)
        // Store the project instruction only once the chat is saved under that project.
        guard errorMessage == errorBeforeAssign, !name.isEmpty else { return }
        let store = ProjectInstructionStore()
        store.setInstruction(instruction, for: name)
        guard let projectInstruction = store.instruction(for: name) else { return }
        if conversation.id == activeConversationID {
            if currentSystemInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                await updateSystemInstruction(projectInstruction)
            }
        } else {
            do {
                let updated = try await conversationStore.applyDefaultSystemInstruction(projectInstruction, id: conversation.id)
                upsertRecentConversation(updated)
                if let onConversationSaved { await onConversationSaved(updated) }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func resolveConflictCopy(_ conversation: ConversationSummary) async {
        await applyStoreUpdate {
            try await conversationStore.clearSyncConflictMarker(id: conversation.id)
        }
    }

    /// Runs a history mutation, then refreshes the list, widgets and sync observers.
    private func applyStoreUpdate(_ update: () async throws -> LocalConversation) async {
        do {
            let previousDates = Dictionary(recentConversations.map { ($0.id, $0.updatedAt) }, uniquingKeysWith: max)
            let updated = try await update()
            saveBaselines[updated.id] = previousDates[updated.id]
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
            if let onConversationSaved {
                await onConversationSaved(updated)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Starts a fresh MLX chat session and clears the previous conversation.
    /// Starts a chat from one exchange made elsewhere, such as a model comparison.
    /// Returns false when the current chat could not be left.
    func adoptExchange(prompt: String, reply: String, modelName: String) async -> Bool {
        guard !isBusy else { return false }
        await newConversation()
        guard messages.isEmpty, !isBusy else { return false }
        messages = [
            ChatMessage(id: UUID(), role: .user, content: prompt),
            ChatMessage(id: UUID(), role: .assistant, content: reply, modelName: modelName)
        ]
        needsEngineHistorySync = true
        return await saveCurrentConversationIfNeeded()
    }

    func newConversation(discardingCurrent: Bool = false) async {
        if discardingCurrent {
            messages = []
            resetConversationIdentity()
            needsEngineHistorySync = true
        }
        guard !isLoadingModel, !isBenchmarking, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation else { return }

        _ = beginConversationSwitch()
        guard operationState.beginReset(stoppingGeneration: isGenerating) else { return }
        pendingMCPApproval = nil
        if isGenerating {
            stopRequested = true
            await engine.stopGeneration()
            await waitForGenerationToFinish()
        }
        guard await saveCurrentConversationIfNeeded() else {
            operationState.finishReset()
            return
        }
        errorMessage = nil
        modelLoadError = nil

        var resetSucceeded = true
        if loadedModelID != nil {
            do {
                try await engine.reset()
            } catch {
                await waitForGenerationToFinish()
                errorMessage = error.localizedDescription
                resetSucceeded = false
            }
        }

        if resetSucceeded {
            messages = []
            resetConversationIdentity()
            activeSkillIDs = []
            liveTokensPerSecond = nil
            liveGeneratedCharacters = 0
            prefillProgress = nil
            needsEngineHistorySync = false
        }
        operationState.finishReset()
        publishWidgetSnapshot()
        await loadPendingModelIfPossible()
    }

    /// Schedules reading and opening a chat picked in a list.
    func queueOpen(id: UUID) {
        let switchToken = beginConversationSwitch()
        openConversationTask = Task { @MainActor [weak self] in
            await self?.performOpenConversation(id: id, switchToken: switchToken)
        }
    }

    /// Schedules opening a saved conversation immediately without loading an MLX model.
    func queueRestore(_ conversation: LocalConversation) {
        let switchToken = beginConversationSwitch()
        openConversationTask = Task { @MainActor [weak self] in
            await self?.performOpenConversation(conversation, switchToken: switchToken)
        }
    }

    /// Opens a saved conversation immediately regardless of whether any model is loaded or installed.
    func openConversation(_ conversation: LocalConversation) async {
        let switchToken = beginConversationSwitch()
        await performOpenConversation(conversation, switchToken: switchToken)
    }

    /// Opens a saved conversation by ID without loading an MLX model.
    func openConversation(id: UUID) async {
        await performOpenConversation(id: id, switchToken: beginConversationSwitch())
    }

    private func performOpenConversation(id: UUID, switchToken: UInt64) async {
        do {
            guard let conversation = try await conversationStore.readConversation(id: id) else {
                guard conversationSwitchGeneration == switchToken else { return }
                errorMessage = localizedString("This conversation is no longer available in local history.")
                return
            }
            await performOpenConversation(conversation, switchToken: switchToken)
        } catch {
            guard conversationSwitchGeneration == switchToken else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Invalidates any pending open request and returns the token of the new one.
    private func beginConversationSwitch() -> UInt64 {
        conversationSwitchGeneration &+= 1
        openConversationTask?.cancel()
        openConversationTask = nil
        return conversationSwitchGeneration
    }

    private func performOpenConversation(_ conversation: LocalConversation, switchToken: UInt64) async {
        guard conversationSwitchGeneration == switchToken else { return }

        pendingMCPApproval = nil
        if isGenerating {
            stopRequested = true
            await engine.stopGeneration()
            await waitForGenerationToFinish()
            guard conversationSwitchGeneration == switchToken else { return }
        }

        if conversationID != conversation.id {
            _ = await saveCurrentConversationIfNeeded()
            guard conversationSwitchGeneration == switchToken else { return }
        }

        let resolvedConversation: LocalConversation
        if let stored = try? await conversationStore.readConversation(id: conversation.id) {
            resolvedConversation = stored
        } else {
            resolvedConversation = conversation
        }
        guard conversationSwitchGeneration == switchToken else { return }

        isPrivateChat = false
        isWebSearchEnabled = false
        memoriesUsed = []
        conversationID = resolvedConversation.id
        activeConversationID = resolvedConversation.id
        conversationCreatedAt = resolvedConversation.createdAt
        currentConversationTitle = resolvedConversation.title
        conversationModelID = resolvedConversation.modelID
        conversationModelName = resolvedConversation.modelName
        messages = resolvedConversation.messages
        currentSystemInstruction = resolvedConversation.systemInstruction ?? ""
        activeSkillIDs = resolvedConversation.activeSkillIDs ?? []
        contextTokenCount = nil
        liveTokensPerSecond = resolvedConversation.messages.last(where: { $0.role == .assistant })?.generationMetrics?.tokensPerSecond
        liveGeneratedCharacters = 0
        prefillProgress = nil
        errorMessage = nil
        modelLoadError = nil
        needsEngineHistorySync = true
        persistedState = currentPersistedState
        storedMessages = messages
        publishWidgetSnapshot()
    }

    /// Brings the open chat up to date after a sync changed the store underneath it.
    func reconcileOpenConversation(afterDeletions hasDeletions: Bool) async {
        guard !isBusy, !isPrivateChat, messages.contains(where: { $0.role == .user }) else { return }
        let openID = conversationID
        guard let result = try? await conversationStore.readConversation(id: openID),
              !isBusy, conversationID == openID
        else {
            let isMissing = (try? await conversationStore.readConversation(id: openID)) == nil
            if hasDeletions, isMissing, !isBusy, conversationID == openID {
                await newConversation(discardingCurrent: true)
            }
            return
        }
        if result.messages.map(\.id) != messages.map(\.id)
            || result.messages.map(\.content) != messages.map(\.content) {
            await openConversation(id: openID)
        }
    }

    /// Gives the chat a fresh identity, without touching the transcript or active skills.
    func resetConversationIdentity() {
        let nextID = UUID()
        isPrivateChat = false
        isWebSearchEnabled = false
        memoriesUsed = []
        conversationID = nextID
        activeConversationID = nextID
        conversationCreatedAt = .now
        currentConversationTitle = LocalConversation.untitledTitle
        conversationModelID = nil
        conversationModelName = nil
        currentSystemInstruction = ""
        contextTokenCount = nil
        persistedState = nil
        storedMessages = nil
    }

    private var currentPersistedState: PersistedConversationState {
        PersistedConversationState(
            id: conversationID,
            messages: messages,
            systemInstruction: currentSystemInstruction,
            activeSkillIDs: activeSkillIDs
        )
    }

    @discardableResult
    func saveCurrentConversationIfNeeded(isFinalSave: Bool = false) async -> Bool {
        guard !isPrivateChat else { return true }
        guard messages.contains(where: { $0.role == .user }) else { return true }
        // Saving an unchanged chat would date it now and overwrite a newer copy from another device.
        guard persistedState != currentPersistedState else { return true }

        let savingConversationID = conversationID
        let savingCreatedAt = conversationCreatedAt
        let savingModelID = conversationModelID ?? loadedModelID
        let savingModelName = conversationModelName ?? loadedModelName
        let savingInstruction = currentSystemInstruction
        let savingSkillIDs = activeSkillIDs
        let isStillGenerating = isGenerating && !isFinalSave
        let savingMessages = messages.filter { message in
            !(isStillGenerating && message.role == .assistant && message.content.isEmpty && (message.reasoningContent ?? "").isEmpty)
        }

        do {
            let existing = try await conversationStore.readConversation(id: savingConversationID)
            let conversation = LocalConversation(
                id: savingConversationID,
                title: existing?.title,
                createdAt: existing?.createdAt ?? savingCreatedAt,
                modelID: existing?.modelID ?? savingModelID,
                modelName: existing?.modelName ?? savingModelName,
                systemInstruction: savingInstruction.isEmpty ? nil : savingInstruction,
                isPinned: existing?.isPinned,
                projectName: existing?.projectName,
                activeSkillIDs: savingSkillIDs.isEmpty ? nil : savingSkillIDs,
                syncConflictOriginalID: existing?.syncConflictOriginalID,
                messages: savingMessages
            )
            if let existing {
                saveBaselines[savingConversationID] = existing.updatedAt
                try await keepExternalVersion(existing, savingMessages: savingMessages)
            }
            let savedConversation = try await conversationStore.save(conversation)
            if conversationID == savingConversationID {
                currentConversationTitle = savedConversation.title
                storedMessages = savedConversation.messages
            }
            upsertRecentConversation(savedConversation)
            if !isGenerating || isFinalSave {
                // Only a state that reached the sync observers counts as persisted.
                persistedState = PersistedConversationState(
                    id: savingConversationID,
                    messages: savingMessages,
                    systemInstruction: savingInstruction,
                    activeSkillIDs: savingSkillIDs
                )
                publishWidgetSnapshot()
                if let onConversationSaved {
                    await onConversationSaved(savedConversation)
                }
            }
            return true
        } catch {
            if conversationID == savingConversationID {
                errorMessage = error.localizedDescription
            }
            return false
        }
    }

    /// Keeps a copy of a version written by something else, such as a sync, before replacing it.
    private func keepExternalVersion(_ existing: LocalConversation, savingMessages: [ChatMessage]) async throws {
        guard existing.id == conversationID, let storedMessages else { return }
        func sameText(_ lhs: [ChatMessage], _ rhs: [ChatMessage]) -> Bool {
            lhs.elementsEqual(rhs) { $0.id == $1.id && $0.content == $1.content }
        }
        guard !sameText(existing.messages, storedMessages), !sameText(existing.messages, savingMessages) else { return }
        let copy = try ConversationSyncMerger.makeConflictCopy(
            of: existing,
            originalID: existing.syncConflictOriginalID ?? existing.id
        )
        upsertRecentConversation(try await conversationStore.save(copy, preserveTimestamp: true))
    }

    private func upsertRecentConversation(_ conversation: LocalConversation) {
        let summary = ConversationSummary(conversation)
        if let index = recentConversations.firstIndex(where: { $0.id == summary.id }) {
            recentConversations[index] = summary
        } else {
            recentConversations.insert(summary, at: 0)
        }
        recentConversations.sort(by: ConversationSummary.isMoreRecent)
    }
}
