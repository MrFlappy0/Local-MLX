import CoreImage
import Foundation
import FoundationModels
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers

/// Replies from Apple's built-in model.
extension LocalChatEngine {
    func streamAppleResponse(
        to prompt: String,
        settings: GenerationSettings,
        conversation: AppleModelConversation
    ) -> AsyncThrowingStream<LocalChatEngineUpdate, Error> {
        let (stream, continuation) = AsyncThrowingStream<LocalChatEngineUpdate, Error>.makeStream()
        lastProcessedPromptTokenCount = nil
        operation = .generating

        let task = Task {
            await generateAppleResponse(
                to: prompt,
                settings: settings,
                conversation: conversation,
                continuation: continuation
            )
        }
        generationTask = task

        continuation.onTermination = { @Sendable termination in
            if case .cancelled = termination {
                task.cancel()
            }
        }
        return stream
    }

    private func generateAppleResponse(
        to prompt: String,
        settings: GenerationSettings,
        conversation: AppleModelConversation,
        continuation: AsyncThrowingStream<LocalChatEngineUpdate, Error>.Continuation
    ) async {
        defer {
            if case .generating = operation {
                operation = .idle
            }
            generationTask = nil
        }

        let clock = ContinuousClock()
        let startedAt = clock.now
        var firstOutputTime: TimeInterval?
        var received = ""
        var reply = ""
        var inputTokens = 0
        var outputTokens = 0
        var stopFilter = StopSequenceFilter(stopSequences: settings.stopSequences)
        var failure: (any Error)?

        func emit(_ text: String) {
            guard !text.isEmpty else { return }
            reply.append(contentsOf: text)
            continuation.yield(.text(text))
        }

        do {
            let session = LanguageModelSession(
                model: SystemLanguageModel.default,
                transcript: conversation.transcript
            )
            let snapshots = session.streamResponse(
                to: prompt,
                options: AppleModelConversation.options(for: settings)
            )
            for try await snapshot in snapshots {
                try Task.checkCancellation()
                inputTokens = snapshot.usage.input.totalTokenCount
                outputTokens = snapshot.usage.output.totalTokenCount
                let delta = AppleModelConversation.delta(from: received, to: snapshot.content)
                guard !delta.isEmpty else { continue }
                received = snapshot.content
                if firstOutputTime == nil {
                    firstOutputTime = Self.seconds(from: startedAt.duration(to: clock.now))
                }
                let step = stopFilter.push(delta)
                emit(step.emitted)
                if step.didHitStop { break }
            }
            try Task.checkCancellation()
            emit(stopFilter.flush())
        } catch {
            failure = Task.isCancelled ? CancellationError() : AppleModelError.readable(error)
        }

        // Keep the exchange, even partial, so the next turn has the same context as the transcript.
        if !reply.isEmpty {
            appleConversation?.turns += [
                AppleModelTurn(role: .user, text: prompt),
                AppleModelTurn(role: .assistant, text: reply)
            ]
        }

        if !reply.isEmpty {
            let totalDuration = Self.seconds(from: startedAt.duration(to: clock.now))
            continuation.yield(.metrics(GenerationMetrics(
                timeToFirstToken: firstOutputTime,
                generatedTokenCount: outputTokens > 0 ? outputTokens : nil,
                generationDuration: max(totalDuration - (firstOutputTime ?? 0), 0),
                tokenCountSource: outputTokens > 0 ? .model : nil,
                promptTokenCount: inputTokens > 0 ? inputTokens : nil
            )))
        }
        if inputTokens > 0 {
            lastProcessedPromptTokenCount = inputTokens
            continuation.yield(.contextTokens(inputTokens))
        }

        if let failure {
            continuation.finish(throwing: failure)
            return
        }
        let reason: LocalGenerationFinishReason = if stopFilter.didHitStop {
            .stopSequence
        } else if outputTokens >= settings.maxOutputTokens {
            .length
        } else {
            .stop
        }
        continuation.yield(.finished(reason))
        continuation.finish()
    }
}
