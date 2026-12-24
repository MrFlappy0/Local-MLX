import Foundation

extension LocalChatViewModel {
    /// Serves an external local API request without changing the visible conversation or its history.
    func streamExternalCompletion(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error> {
        let eventStream = try await streamExternalCompletionEvents(messages: messages, settings: settings)
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let task = Task.detached(priority: .userInitiated) {
            do {
                for try await event in eventStream {
                    try Task.checkCancellation()
                    if case .text(let chunk) = event {
                        continuation.yield(chunk)
                    }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { @Sendable termination in
            if case .cancelled = termination {
                task.cancel()
            }
        }
        return stream
    }

    /// Serves an external local API request with finish reasons and token usage events.
    func streamExternalCompletionEvents(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<LocalExternalCompletionEvent, Error> {
        if loadedModelID == nil, let request = unloadedModelRequest {
            await load(
                modelID: request.modelID,
                name: request.name,
                directoryURL: request.directoryURL,
                kind: request.kind,
                performanceProfile: settings.performanceProfile,
                draftModelURL: request.draftModelURL,
                draftModelEstimatedBytes: request.draftModelEstimatedBytes
            )
        }
        guard loadedModelID != nil else {
            throw LocalChatViewModelError.modelNotLoaded
        }
        activeExternalRequestCount += 1
        recordModelActivity()
        publishWidgetSnapshot()
        do {
            let modelStream = try await engine.streamExternalCompletionEvents(messages: messages, settings: settings)
            let (stream, continuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
            let forwardingTask = Task.detached(priority: .userInitiated) { [weak self] in
                defer {
                    Task { @MainActor [weak self] in
                        await self?.engine.stopExternalGeneration()
                        self?.finishExternalRequest()
                    }
                }
                do {
                    for try await event in modelStream {
                        try Task.checkCancellation()
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable termination in
                if case .cancelled = termination {
                    forwardingTask.cancel()
                }
            }
            return stream
        } catch {
            finishExternalRequest()
            throw error
        }
    }

    private func finishExternalRequest() {
        guard activeExternalRequestCount > 0 else { return }
        activeExternalRequestCount -= 1
        guard activeExternalRequestCount == 0 else { return }
        recordModelActivity()
        publishWidgetSnapshot()
        Task {
            await refreshMemorySnapshot()
            await loadPendingModelIfPossible()
        }
    }
}
