import Foundation

nonisolated struct ChatStreamBatch: Sendable {
    var textDelta: String = ""
    var reasoningDelta: String = ""
    var tokenEventCount: Int = 0
    var isThinking: Bool?
    var prefillProgress: Double?
    var clearPrefillProgress: Bool = false
    var metrics: GenerationMetrics?
    var contextTokenCount: Int?
    var hitOutputLimit = false

    var isEmpty: Bool {
        textDelta.isEmpty
            && reasoningDelta.isEmpty
            && isThinking == nil
            && prefillProgress == nil
            && !clearPrefillProgress
            && metrics == nil
            && contextTokenCount == nil
            && !hitOutputLimit
    }
}

/// Consumes `LocalChatEngineUpdate` off `@MainActor`, coalescing token chunks into ~33 ms batches
/// so SwiftUI / `@MainActor` only wakes at display cadence instead of once per token.
nonisolated enum ChatStreamCoalescer {
    /// `@concurrent` is required: a plain nonisolated async function runs on the caller's actor in this project.
    @concurrent
    nonisolated static func consume(
        stream: AsyncThrowingStream<LocalChatEngineUpdate, Error>,
        flushInterval: Duration = .milliseconds(33),
        onBatch: @MainActor @Sendable (ChatStreamBatch) -> Void
    ) async throws {
        var batch = ChatStreamBatch()
        let clock = ContinuousClock()
        var lastFlush = clock.now
        var lastReportedPrefill = -1.0

        for try await update in stream {
            try Task.checkCancellation()

            var shouldFlushNow = false
            switch update {
            case .text(let chunk):
                batch.textDelta.append(contentsOf: chunk)
                batch.tokenEventCount += 1
                batch.isThinking = false
                batch.clearPrefillProgress = true
                batch.prefillProgress = nil
            case .reasoning(let thought):
                batch.reasoningDelta.append(contentsOf: thought)
                batch.tokenEventCount += 1
                batch.isThinking = true
                batch.clearPrefillProgress = true
                batch.prefillProgress = nil
            case .prefillProgress(let processed, let total):
                if total > 0 {
                    let ratio = min(max(Double(processed) / Double(total), 0), 1)
                    if abs(ratio - lastReportedPrefill) >= 0.02 || ratio >= 1.0 {
                        lastReportedPrefill = ratio
                        batch.prefillProgress = ratio
                        batch.clearPrefillProgress = false
                    }
                }
            case .metrics(let metrics):
                batch.metrics = metrics
                shouldFlushNow = true
            case .contextTokens(let count):
                batch.contextTokenCount = count
                shouldFlushNow = true
            case .finished(let reason):
                if case .length = reason { batch.hitOutputLimit = true }
                shouldFlushNow = true
            }

            if shouldFlushNow || lastFlush.duration(to: clock.now) >= flushInterval {
                if !batch.isEmpty {
                    let readyBatch = batch
                    batch = ChatStreamBatch()
                    lastFlush = clock.now
                    await onBatch(readyBatch)
                }
            }
        }

        if !batch.isEmpty {
            await onBatch(batch)
        }
    }
}
