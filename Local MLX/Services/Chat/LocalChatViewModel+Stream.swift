import Foundation

extension LocalChatViewModel {
    func consumeEngineStream(
        _ stream: AsyncThrowingStream<LocalChatEngineUpdate, Error>,
        for messageID: UUID,
        expectedConversationID: UUID?
    ) async throws {
        try await ChatStreamCoalescer.consume(stream: stream) { [weak self] batch in
            guard let self else { return }
            if let expectedConversationID, self.activeConversationID != expectedConversationID {
                return
            }
            self.applyStreamBatch(batch, for: messageID)
        }
    }

    private func applyStreamBatch(_ batch: ChatStreamBatch, for messageID: UUID) {
        if let thinking = batch.isThinking {
            pendingIsThinking = thinking
            // Writing the same value would redraw everything that shows the operation state.
            if operationState.isThinking != thinking {
                operationState.setThinking(thinking)
            }
        }
        if batch.clearPrefillProgress {
            // Writing nil over nil would still redraw the whole chat for every fragment.
            if prefillProgress != nil { prefillProgress = nil }
        } else if let progress = batch.prefillProgress {
            prefillProgress = progress
        }

        let hasText = !batch.textDelta.isEmpty
        let hasReasoning = !batch.reasoningDelta.isEmpty
        if hasText || hasReasoning {
            if streamFirstChunkAt == nil {
                streamFirstChunkAt = .now
            }
            let targetIndex: Int? = if messages.last?.id == messageID {
                messages.index(before: messages.endIndex)
            } else {
                messages.firstIndex(where: { $0.id == messageID })
            }
            if let index = targetIndex {
                if hasText {
                    messages[index].content.append(contentsOf: batch.textDelta)
                }
                if hasReasoning {
                    var currentReasoning = messages[index].reasoningContent ?? ""
                    currentReasoning.append(contentsOf: batch.reasoningDelta)
                    messages[index].reasoningContent = currentReasoning
                }
            }
            liveGeneratedCharacters += batch.textDelta.count
            approximateTokenEvents += max(batch.tokenEventCount, 1)

            if let first = streamFirstChunkAt {
                let elapsed = Date.now.timeIntervalSince(first)
                // The composer and inspector redraw on each new speed, so it changes a few times
                // a second rather than with every batch.
                if elapsed >= 0.35, approximateTokenEvents >= 4,
                   Date.now.timeIntervalSince(lastThroughputSampleDate) >= 0.25 {
                    let measured = Double(approximateTokenEvents) / elapsed
                    liveTokensPerSecond = measured
                    recordThroughputSample(measured)
                }
            }

            generationActivity.update(
                isThinking: isThinking,
                generatedCharacters: liveGeneratedCharacters,
                tokensPerSecond: liveTokensPerSecond,
                conversationTitle: currentConversationTitle
            )

            scheduleGenerationSave()
        } else if batch.tokenEventCount > 0 {
            approximateTokenEvents += batch.tokenEventCount
        }

        if let metrics = batch.metrics {
            set(metrics, on: messageID)
            if let tps = metrics.tokensPerSecond {
                liveTokensPerSecond = tps
                recordThroughputSample(tps)
            }
        }
        // Arrives after the metrics, which carry it into saved history and reply versions.
        if batch.hitOutputLimit, let index = messages.firstIndex(where: { $0.id == messageID }) {
            messages[index].generationMetrics?.hitOutputLimit = true
        }
        if let count = batch.contextTokenCount {
            contextTokenCount = count
        }
    }

    private func set(_ metrics: GenerationMetrics, on messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].generationMetrics = metrics
    }

    func message(withID id: UUID) -> ChatMessage? {
        messages.first(where: { $0.id == id })
    }

    func removeMessage(withID id: UUID) {
        messages.removeAll(where: { $0.id == id })
    }

    func removeEmptyAssistantMessage(withID id: UUID) {
        guard let message = message(withID: id),
              message.content.isEmpty,
              (message.reasoningContent ?? "").isEmpty
        else { return }
        removeMessage(withID: id)
    }

    func finishGeneration() {
        operationState.finish(.generation)
        stopRequested = false
        #if os(iOS)
        if errorMessage == nil {
            IOSHaptics.notifySuccess()
        } else {
            IOSHaptics.notifyWarning()
        }
        #endif
        let waiters = generationCompletionWaiters
        generationCompletionWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
    }

    func waitForGenerationToFinish() async {
        guard isGenerating else { return }
        await withCheckedContinuation { continuation in
            generationCompletionWaiters.append(continuation)
        }
    }

    private func scheduleGenerationSave() {
        guard generationSaveTask == nil else { return }
        generationSaveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.generationSaveTask = nil }
            do {
                try await Task.sleep(for: .seconds(12))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            _ = await self.saveCurrentConversationIfNeeded()
        }
    }

    private func recordThroughputSample(_ tokensPerSecond: Double) {
        guard tokensPerSecond.isFinite, tokensPerSecond > 0 else { return }
        let now = Date.now
        guard now.timeIntervalSince(lastThroughputSampleDate) >= 0.25 else { return }
        lastThroughputSampleDate = now
        let nextIndex = (liveThroughputSamples.last?.index ?? 0) + 1
        liveThroughputSamples.append(ThroughputSample(index: nextIndex, tokensPerSecond: tokensPerSecond))
        if liveThroughputSamples.count > 48 {
            liveThroughputSamples.removeFirst(liveThroughputSamples.count - 48)
        }
    }

    func finishPendingGenerationSave() async {
        guard let generationSaveTask else { return }
        generationSaveTask.cancel()
        await generationSaveTask.value
        self.generationSaveTask = nil
    }
}
