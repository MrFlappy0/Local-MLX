import CoreImage
import Foundation
import FoundationModels
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers

/// Requests from the local API, kept apart from the chat on screen.
extension LocalChatEngine {
    /// Generates a response for the localhost API with finish reasons and exact token usage when available.
    func streamExternalCompletionEvents(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<LocalExternalCompletionEvent, Error> {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard appleConversation == nil else {
            throw AppleModelError.unsupportedFeature
        }
        guard let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }
        guard !messages.isEmpty else {
            throw LocalChatEngineError.invalidExternalMessages
        }

        operation = .externalGenerating
        var handedOffToTask = false
        defer {
            if !handedOffToTask, case .externalGenerating = operation {
                operation = .idle
            }
        }

        var instructionParts = [String]()
        var transcript = [Chat.Message]()
        var normalizedConversation = [LocalAPIMessage]()
        var conversationHasStarted = false
        for message in messages {
            let content = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !content.isEmpty else {
                throw LocalChatEngineError.invalidExternalMessages
            }
            switch message.role.lowercased() {
            case "system":
                guard !conversationHasStarted else {
                    throw LocalChatEngineError.invalidExternalMessages
                }
                instructionParts.append(content)
            case "user":
                conversationHasStarted = true
                transcript.append(.user(content))
                normalizedConversation.append(LocalAPIMessage(role: "user", content: content))
            case "assistant":
                conversationHasStarted = true
                transcript.append(.assistant(content))
                normalizedConversation.append(LocalAPIMessage(role: "assistant", content: content))
            default:
                throw LocalChatEngineError.unsupportedExternalRole(message.role)
            }
        }
        guard messages.last?.role.lowercased() == "user",
              let lastPrompt = transcript.last?.content
        else {
            throw LocalChatEngineError.externalRequestMustEndWithUser
        }

        let parameters = settings.sanitized
        applyMemoryPolicy(for: parameters.performanceProfile)
        let generateParameters = Self.makeGenerateParameters(
            base: modelContainer.defaultGenerateParameters,
            settings: parameters
        )
        let joinedInstructions = instructionParts.isEmpty ? nil : instructionParts.joined(separator: "\n\n")
        let containerID = ObjectIdentifier(modelContainer)
        let prefixConversation = Array(normalizedConversation.dropLast())

        let apiSession: ChatSession
        if let exactIndex = externalSessions.firstIndex(where: {
            $0.modelContainerID == containerID
                && $0.instructions == joinedInstructions
                && $0.transcript == prefixConversation
        }) {
            let cached = externalSessions.remove(at: exactIndex)
            cached.session.generateParameters = generateParameters
            cached.session.additionalContext = ["enable_thinking": parameters.enableThinking]
            apiSession = cached.session
        } else if !prefixConversation.isEmpty, let prefixMatch = externalSessions.last(where: {
            // A request without history must not fork: `fork(history: [])` continues the cached
            // conversation, which would put one request's messages into another.
            $0.modelContainerID == containerID && $0.instructions == joinedInstructions
        }) {
            let forked = await prefixMatch.session.fork(history: Array(transcript.dropLast()))
            forked.generateParameters = generateParameters
            forked.additionalContext = ["enable_thinking": parameters.enableThinking]
            apiSession = forked
        } else {
            apiSession = ChatSession(
                modelContainer,
                instructions: joinedInstructions,
                history: Array(transcript.dropLast()),
                speculativeDecoding: speculativeConfig,
                generateParameters: generateParameters,
                additionalContext: ["enable_thinking": parameters.enableThinking]
            )
        }

        let (stream, continuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
        let stopSequences = parameters.stopSequences
        let maxOutputTokens = parameters.maxOutputTokens
        let task = Task {
            defer {
                if case .externalGenerating = operation {
                    operation = .idle
                }
                generationTask = nil
                scheduleIdleCacheTrim()
            }
            do {
                var replyBuffer = ""
                var promptTokens: Int?
                var generatedTokens: Int?
                var didHitStop = false
                var stopFilter = StopSequenceFilter(stopSequences: stopSequences)

                try await self.withWiredBudget(for: parameters.performanceProfile) {
                    for try await event in apiSession.streamDetails(to: lastPrompt) {
                        try Task.checkCancellation()
                        switch event {
                        case .chunk(let chunk) where !chunk.isEmpty:
                            let step = stopFilter.push(chunk)
                            if !step.emitted.isEmpty {
                                replyBuffer.append(contentsOf: step.emitted)
                                continuation.yield(.text(step.emitted))
                            }
                            if step.didHitStop {
                                didHitStop = true
                            }
                        case .info(let info):
                            promptTokens = (promptTokens ?? 0) + info.promptTokenCount
                            generatedTokens = (generatedTokens ?? 0) + info.generationTokenCount
                        default:
                            break
                        }
                        if didHitStop {
                            break
                        }
                    }

                    if !didHitStop {
                        let tail = stopFilter.flush()
                        if !tail.isEmpty {
                            replyBuffer.append(contentsOf: tail)
                            continuation.yield(.text(tail))
                        }
                    }

                    await apiSession.synchronize()
                    if !didHitStop {
                        let assistantTurn = LocalAPIMessage(role: "assistant", content: replyBuffer)
                        self.externalSessions.append(
                            CachedExternalSession(
                                modelContainerID: containerID,
                                instructions: joinedInstructions,
                                transcript: normalizedConversation + [assistantTurn],
                                session: apiSession
                            )
                        )
                        if self.externalSessions.count > Self.maxCachedExternalSessions {
                            self.externalSessions.removeFirst(self.externalSessions.count - Self.maxCachedExternalSessions)
                        }
                    }
                }

                let finishReason: String
                if didHitStop {
                    finishReason = "stop"
                } else if let generatedTokens, generatedTokens >= maxOutputTokens {
                    finishReason = "length"
                } else {
                    finishReason = "stop"
                }
                continuation.yield(.completed(
                    finishReason: finishReason,
                    promptTokens: promptTokens,
                    completionTokens: generatedTokens
                ))
                continuation.finish()
            } catch {
                await apiSession.synchronize()
                continuation.finish(throwing: error)
            }
        }
        generationTask = task
        handedOffToTask = true
        continuation.onTermination = { @Sendable termination in
            if case .cancelled = termination {
                task.cancel()
            }
        }
        return stream
    }
}
