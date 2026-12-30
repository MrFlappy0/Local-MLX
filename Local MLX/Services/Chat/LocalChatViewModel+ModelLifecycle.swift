import Foundation

extension LocalChatViewModel {
    /// iOS forbids GPU work in the background, so every inference stops before the app is suspended.
    func handleBackgroundTransition() async {
        ResponseSpeechCoordinator.shared.stop()
        cancelModelLoad()
        cancelBenchmark?()
        await stopGeneration()
        await engine.stopExternalGeneration()
        await NeuralVoiceEngine.shared.unload()
        await engine.trimCacheForBackground()
        await refreshMemorySnapshot()
    }

    func handleMemoryWarning() async {
        ResponseSpeechCoordinator.shared.stop()
        await NeuralVoiceEngine.shared.unload()
        let shouldUnloadIfIdle = AppleSiliconHardwareProfile.current.isMobileDevice
            && operationState == .idle
            && !isServingExternalRequest
        let didUnload = await engine.handleMemoryPressure(unloadIfIdle: shouldUnloadIfIdle)
        if didUnload {
            if let activeModelRequest {
                unloadedModelRequest = activeModelRequest
            }
            autoUnloadTask?.cancel()
            autoUnloadTask = nil
            clearLoadedModelState()
            contextTokenCount = nil
            needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
        }
        await refreshMemorySnapshot()
        publishWidgetSnapshot()
    }

    /// Mac memory pressure: gives back what can be rebuilt. The model and any speech stay.
    func releaseReclaimableMemory() async {
        _ = await engine.handleMemoryPressure(unloadIfIdle: false)
        await refreshMemorySnapshot()
    }

    /// Returns cached GPU buffers to the system. The model stays loaded.
    func freeGPUCache() async {
        guard !isBusy else { return }
        await engine.trimCacheForBackground()
        await refreshMemorySnapshot()
    }

    func refreshMemorySnapshot() async {
        let snapshot = await engine.memorySnapshot()
        // Read every few seconds: an unchanged value must not redraw the views that show it.
        if gpuMemorySnapshot != snapshot { gpuMemorySnapshot = snapshot }
        if loadedModelMemoryBytes == nil {
            loadedModelMemoryBytes = snapshot.modelBytes
        }
    }

    func load(
        modelID: UUID,
        name: String,
        directoryURL: URL,
        kind: LocalModelKind = .text,
        performanceProfile: MLXPerformanceProfile = .platformDefault,
        draftModelURL: URL? = nil,
        draftModelEstimatedBytes: Int = 0,
        initialSettings: GenerationSettings? = nil
    ) async {
        let request = ModelLoadRequest(
            modelID: modelID,
            name: name,
            directoryURL: directoryURL,
            kind: kind,
            performanceProfile: performanceProfile,
            draftModelURL: draftModelURL,
            draftModelEstimatedBytes: draftModelEstimatedBytes,
            initialSettings: initialSettings
        )
        if isAlreadyLoaded(request) {
            pendingModelLoad = nil
            modelLoadError = nil
            recordModelActivity()
            return
        }
        pendingModelLoad = request
        await loadPendingModelIfPossible()
    }

    func loadPendingModelIfPossible() async {
        guard !isBusy,
              let request = pendingModelLoad
        else {
            return
        }
        pendingModelLoad = nil
        guard !isAlreadyLoaded(request) else { return }
        let isAppleModel = request.modelID == LocalModel.appleIntelligenceID
        // Weight guardrails only apply to downloaded models.
        if !isAppleModel, let refusal = loadRefusal(request.directoryURL) {
            modelLoadError = refusal
            return
        }

        guard operationState.begin(.modelLoad) else {
            pendingModelLoad = request
            return
        }
        let isRestoringUnloadedModel = unloadedModelRequest?.modelID == request.modelID
            && unloadedModelRequest?.kind == request.kind
        let hasActiveTranscript = hasOpenConversation
        // The Apple model has no weights to read, so there is nothing worth cancelling.
        modelLoadProgress = ModelLoadProgress(modelName: request.name, isCancellable: !isAppleModel)

        if !isRestoringUnloadedModel {
            guard await saveCurrentConversationIfNeeded() else {
                // A cancelled load must not come back later.
                if !isModelLoadCancelled, pendingModelLoad == nil { pendingModelLoad = request }
                finishModelLoad()
                return
            }
            // Cancelled before anything was released: the previous model stays loaded.
            if isModelLoadCancelled {
                finishModelLoad()
                recordModelActivity()
                await loadPendingModelIfPossible()
                return
            }
            // Loading a model must not leave a private chat or turn web search off.
            if !hasActiveTranscript, !isPrivateChat {
                let searchesWeb = isWebSearchEnabled
                resetConversationIdentity()
                messages = []
                isWebSearchEnabled = searchesWeb
            }
        }

        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        errorMessage = nil
        modelLoadError = nil
        clearLoadedModelState()
        lastBenchmarkResult = nil
        publishWidgetSnapshot(statusOverride: localizedString("Loading Model"))
        // Speech models give their memory back before the chat model takes it.
        ResponseSpeechCoordinator.shared.stop()
        await NeuralVoiceEngine.shared.unload()


        generationActivity.startLoading(
            modelName: request.name,
            conversationTitle: currentConversationTitle
        )

        // Cancellation is cooperative: the running engine step always completes, then the
        // model is released. The engine is never interrupted halfway through a step.
        do {
            if isAppleModel {
                try await engine.loadAppleModel()
            } else {
                modelLoadProgress?.phase = .readingModel
                try await engine.load(
                    from: request.directoryURL,
                    kind: request.kind,
                    performanceProfile: request.performanceProfile,
                    draftModelURL: request.draftModelURL,
                    draftModelEstimatedBytes: request.draftModelEstimatedBytes,
                    initialSettings: request.initialSettings
                )
                if !isModelLoadCancelled {
                    modelLoadProgress?.phase = .warmingUp
                    await engine.warmUpLoadedModel(
                        performanceProfile: request.performanceProfile,
                        settings: request.initialSettings
                    )
                }
            }
            if !isModelLoadCancelled {
                let restoringID = conversationID
                if isRestoringUnloadedModel || !messages.isEmpty || !currentSystemInstruction.isEmpty {
                    modelLoadProgress?.phase = .restoringConversation
                    try await engine.restore(
                        history: engineHistory(messages),
                        instructions: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction
                    )
                    contextTokenCount = await engine.contextTokenCount()
                }
                // A chat opened during the restore still has to reach the engine.
                needsEngineHistorySync = restoringID != conversationID
            }
            if isModelLoadCancelled {
                await discardCancelledModelLoad()
            } else {
                // Past this point the model is committed and can no longer be cancelled.
                modelLoadProgress?.isCancellable = false
                loadedModelID = request.modelID
                loadedModelName = request.name
                loadedModelKind = request.kind
                activeModelRequest = request
                // The files at the same path may have changed since the last load.
                cachedContextLimit = nil
                unloadedModelRequest = nil
                lastModelLoadDuration = await engine.loadDuration()
                let snapshot = await engine.memorySnapshot()
                gpuMemorySnapshot = snapshot
                loadedModelMemoryBytes = snapshot.modelBytes
                recordModelActivity()
            }
        } catch {
            if isModelLoadCancelled {
                await discardCancelledModelLoad()
            } else {
                if isRestoringUnloadedModel {
                    _ = await engine.unload()
                }
                needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
                modelLoadError = error.localizedDescription
            }
        }

        // Before the load ends: the widgets must not receive the previous model's measure.
        await refreshMemorySnapshot()
        finishModelLoad()
        recordModelActivity()

        generationActivity.end()
        publishWidgetSnapshot()
        await loadPendingModelIfPossible()
    }

    /// The draft model and the profile are fixed when weights load, so changing either reloads.
    private func isAlreadyLoaded(_ request: ModelLoadRequest) -> Bool {
        loadedModelID == request.modelID
            && loadedModelKind == request.kind
            && activeModelRequest?.draftModelURL == request.draftModelURL
            && activeModelRequest?.performanceProfile == request.performanceProfile
    }

    /// Asks the load in flight to stop. A newer selection queued afterwards still loads.
    func cancelModelLoad() {
        guard isLoadingModel, modelLoadProgress?.isCancellable == true else { return }
        pendingModelLoad = nil
        modelLoadProgress?.isCancelling = true
    }

    private var isModelLoadCancelled: Bool {
        modelLoadProgress?.isCancelling == true
    }

    private func discardCancelledModelLoad() async {
        _ = await engine.unload()
        contextTokenCount = nil
        needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
        gpuMemorySnapshot = await engine.memorySnapshot()
    }

    private func finishModelLoad() {
        modelLoadProgress = nil
        operationState.finish(.modelLoad)
    }

    func setAutoUnloadInterval(_ seconds: Int) {
        let sanitized = max(seconds, 0)
        UserDefaults.standard.set(sanitized, forKey: LocalMLXPreferenceKeys.autoUnloadIntervalSeconds)
        autoUnloadIntervalSeconds = sanitized
        recordModelActivity()
    }

    /// Restarts the idle countdown after meaningful use of the loaded model.
    func recordModelActivity() {
        lastModelActivity = .now
        autoUnloadIntervalSeconds = storedAutoUnloadIntervalSeconds()
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        guard autoUnloadIntervalSeconds > 0,
              loadedModelID != nil,
              !isAppleModelLoaded,
              !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel
        else { return }

        let modelID = loadedModelID
        autoUnloadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.loadedModelID == modelID {
                self.autoUnloadIntervalSeconds = self.storedAutoUnloadIntervalSeconds()
                guard self.autoUnloadIntervalSeconds > 0 else { return }
                guard !self.isServingExternalRequest,
                      !self.isGenerating,
                      !self.isBenchmarking,
                      !self.isLoadingModel,
                      !self.isResettingConversation,
                      !self.isUnloadingModel
                else { return }

                let idleDuration = Date.now.timeIntervalSince(self.lastModelActivity)
                let remaining = Double(self.autoUnloadIntervalSeconds) - idleDuration
                if remaining <= 0 {
                    _ = await self.performUnloadModel(cancellingAutoUnloadTimer: false)
                    return
                }

                do {
                    try await Task.sleep(for: .seconds(min(remaining, 60)))
                } catch {
                    return
                }
            }
        }
    }

    func storedAutoUnloadIntervalSeconds() -> Int {
        guard UserDefaults.standard.object(forKey: LocalMLXPreferenceKeys.autoUnloadIntervalSeconds) != nil else {
            return 1_800
        }
        return max(UserDefaults.standard.integer(forKey: LocalMLXPreferenceKeys.autoUnloadIntervalSeconds), 0)
    }

    /// Releases the active MLX session while preserving the installed model,
    /// selected model identity, transcript, and conversation instructions.
    @discardableResult
    func unloadModel() async -> Bool {
        await performUnloadModel(cancellingAutoUnloadTimer: true)
    }

    private func performUnloadModel(cancellingAutoUnloadTimer: Bool) async -> Bool {
        guard !isBusy
        else { return false }
        guard loadedModelID != nil else { return true }

        guard operationState.begin(.modelUnload) else { return false }
        if cancellingAutoUnloadTimer {
            autoUnloadTask?.cancel()
        }
        autoUnloadTask = nil
        defer { operationState.finish(.modelUnload) }

        await finishPendingGenerationSave()
        guard await saveCurrentConversationIfNeeded() else { return false }
        guard await engine.unload() else { return false }

        unloadedModelRequest = activeModelRequest
        clearLoadedModelState()
        contextTokenCount = nil
        needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
        gpuMemorySnapshot = await engine.memorySnapshot()
        publishWidgetSnapshot()
        return true
    }

    private func clearLoadedModelState() {
        loadedModelID = nil
        loadedModelName = nil
        loadedModelKind = .text
        loadedModelMemoryBytes = nil
        lastModelLoadDuration = nil
    }
}
