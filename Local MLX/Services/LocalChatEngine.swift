import CoreImage
import Foundation
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers

nonisolated struct MLXMemorySnapshot: Equatable, Sendable {
    let activeBytes: Int
    let cacheBytes: Int
    let peakBytes: Int
    let recommendedMaxBytes: Int?
    let modelBytes: Int?

    var totalResidentBytes: Int {
        activeBytes + cacheBytes
    }

    var utilizationRatio: Double? {
        guard let recommendedMaxBytes, recommendedMaxBytes > 0 else { return nil }
        return min(max(Double(activeBytes) / Double(recommendedMaxBytes), 0), 1)
    }
}

nonisolated struct ModelBenchmarkResult: Equatable, Sendable {
    let modelName: String
    let timeToFirstToken: TimeInterval?
    let prefillTokensPerSecond: Double?
    let generationTokensPerSecond: Double?
    let promptTokenCount: Int
    let generatedTokenCount: Int
    let modelMemoryBytes: Int?
    let peakMemoryBytes: Int?
    let speculativeAcceptanceRate: Double?
    let completedAt: Date
}

/// Owns one model container and one conversation session.
///
/// `ChatSession` is not thread-safe. All session access stays on this actor, and
/// load, reset, benchmark, and generation operations are mutually exclusive.
actor LocalChatEngine {
    private enum Operation {
        case idle
        case loading
        case generating
        case externalGenerating
        case benchmarking
        case resetting
    }

    private struct CachedExternalSession {
        let modelContainerID: ObjectIdentifier
        let instructions: String?
        let transcript: [LocalAPIMessage]
        let session: ChatSession
    }

    private var operation = Operation.idle
    private var modelContainer: ModelContainer?
    private var modelKind: LocalModelKind = .text
    private var session: ChatSession?
    private var currentSessionInstructions: String?
    private var speculativeConfig: SpeculativeDecodingConfig?
    private var externalSessions: [CachedExternalSession] = []
    private static let maxCachedExternalSessions = 3
    private var lastProcessedPromptTokenCount: Int?
    private var lastModelLoadDuration: TimeInterval?
    private var loadedModelBytes: Int?
    private var generationTask: Task<Void, Never>?

    /// Computes a safe Metal wired-memory budget for the active Apple Silicon / iPhone hardware and profile.
    nonisolated static func wiredLimitBytes(
        for profile: MLXPerformanceProfile,
        recommendedMaxBytes: Int? = GPU.maxRecommendedWorkingSetBytes(),
        hardwareProfile: AppleSiliconHardwareProfile = .current
    ) -> Int {
        let rawMax = recommendedMaxBytes.flatMap { $0 > 0 ? $0 : nil }
            ?? Int(min(hardwareProfile.physicalMemoryBytes, UInt64(Int.max)))
        let fraction = AppleSiliconHardwareProfile.recommendedWiredFraction(
            for: profile,
            isMobile: hardwareProfile.isMobileDevice,
            physicalMemoryBytes: hardwareProfile.physicalMemoryBytes
        )
        let target = Int(Double(rawMax) * fraction)
        let minimumFloor = hardwareProfile.isMobileDevice ? 256 * 1_024 * 1_024 : 512 * 1_024 * 1_024
        return min(max(target, min(minimumFloor, rawMax)), rawMax)
    }

    private func withWiredBudget<R>(
        for profile: MLXPerformanceProfile,
        _ body: () async throws -> R
    ) async rethrows -> R {
        var wiredBytes = Self.wiredLimitBytes(for: profile)
        if PlatformRuntimeMonitor.isConstrainedThermalState(ProcessInfo.processInfo.thermalState) {
            wiredBytes = max(wiredBytes / 2, 128 * 1_024 * 1_024)
        }
        let ticket = WiredMemoryTicket(
            size: wiredBytes,
            policy: WiredFixedPolicy(limit: wiredBytes),
            kind: .active
        )
        _ = await ticket.start()
        do {
            let result = try await body()
            _ = await ticket.end()
            return result
        } catch {
            _ = await ticket.end()
            throw error
        }
    }

    /// Applies an MLX GPU cache limit aligned with the selected performance profile and device RAM.
    func applyMemoryPolicy(for profile: MLXPerformanceProfile) {
        if let maxRecommended = GPU.maxRecommendedWorkingSetBytes(), maxRecommended > 0 {
            let target = Int(Double(maxRecommended) * profile.cacheLimitFraction)
            let floor = AppleSiliconHardwareProfile.current.isMobileDevice ? 128 * 1_024 * 1_024 : 256 * 1_024 * 1_024
            let bounded = min(max(target, min(floor, maxRecommended)), maxRecommended)
            Memory.cacheLimit = bounded
        }
    }

    /// Loads a model from an app-accessible local directory, clearing stale MLX buffers first.
    /// Optionally attaches a deferred speculative decoding draft model when the main model is text-only.
    func load(
        from directoryURL: URL,
        kind: LocalModelKind = .text,
        performanceProfile: MLXPerformanceProfile = .platformDefault,
        draftModelURL: URL? = nil,
        draftModelEstimatedBytes: Int = 0,
        initialSettings: GenerationSettings? = nil
    ) async throws {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }

        operation = .loading
        defer { operation = .idle }

        // Release the previous session and clear MLX cache buffers before loading another large model.
        session = nil
        currentSessionInstructions = nil
        externalSessions.removeAll()
        modelContainer = nil
        speculativeConfig = nil
        lastProcessedPromptTokenCount = nil
        loadedModelBytes = nil
        lastModelLoadDuration = nil
        Memory.clearCache()
        applyMemoryPolicy(for: performanceProfile)

        let clock = ContinuousClock()
        let loadStartedAt = clock.now

        let container: ModelContainer
        switch kind {
        case .text:
            container = try await LLMModelFactory.shared.loadContainer(
                from: directoryURL,
                using: #huggingFaceTokenizerLoader()
            )
        case .vision:
            container = try await VLMModelFactory.shared.loadContainer(
                from: directoryURL,
                using: #huggingFaceTokenizerLoader()
            )
        }

        lastModelLoadDuration = Self.seconds(from: loadStartedAt.duration(to: clock.now))
        loadedModelBytes = try? await container.memory().total
        modelContainer = container
        modelKind = kind

        if kind == .text, let draftModelURL {
            let resolvedDraftBytes = draftModelEstimatedBytes > 0
                ? draftModelEstimatedBytes
                : Self.directoryModelWeightBytes(at: draftModelURL)
            speculativeConfig = SpeculativeDecodingConfig(
                draftModelBytes: max(resolvedDraftBytes, 0),
                numDraftTokens: 5,
                memoryPolicy: .recommendedWorkingSet
            ) {
                try await LLMModelFactory.shared.loadContainer(
                    from: draftModelURL,
                    using: #huggingFaceTokenizerLoader()
                )
            }
        }

        let initialParams = initialSettings.map {
            Self.makeGenerateParameters(base: container.defaultGenerateParameters, settings: $0.sanitized)
        } ?? container.defaultGenerateParameters

        session = ChatSession(
            container,
            instructions: nil,
            speculativeDecoding: speculativeConfig,
            generateParameters: initialParams,
            processing: Self.visionProcessing(for: kind)
        )
    }

    private nonisolated static func visionProcessing(for kind: LocalModelKind) -> UserInput.Processing {
        guard kind == .vision else { return .init() }
        let side: CGFloat = AppleSiliconHardwareProfile.current.isMobileDevice ? 512 : 768
        return UserInput.Processing(resize: CGSize(width: side, height: side))
    }

    /// Updates the system instructions for the active conversation without resetting its history.
    func setInstructions(_ instructions: String?) throws {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard let session else {
            throw LocalChatEngineError.modelNotLoaded
        }
        let trimmed = instructions?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed?.isEmpty == false ? trimmed : nil
        guard session.instructions != normalized else {
            currentSessionInstructions = normalized
            return
        }
        session.instructions = normalized
        currentSessionInstructions = normalized
    }

    /// Returns the full prompt size reported by MLX for the most recent response.
    func contextTokenCount() -> Int? {
        lastProcessedPromptTokenCount
    }

    /// Returns the time in seconds taken to load the current model container.
    func loadDuration() -> TimeInterval? {
        lastModelLoadDuration
    }

    /// Returns a current snapshot of MLX GPU active, cache, peak, and model tensor memory.
    func memorySnapshot() -> MLXMemorySnapshot {
        MLXMemorySnapshot(
            activeBytes: Memory.activeMemory,
            cacheBytes: Memory.cacheMemory,
            peakBytes: Memory.peakMemory,
            recommendedMaxBytes: GPU.maxRecommendedWorkingSetBytes(),
            modelBytes: loadedModelBytes
        )
    }

    /// Releases the active session only when the engine is idle. No model files
    /// or conversation data are touched. `false` means generation, loading, or
    /// another model operation still owns the container.
    func unload() -> Bool {
        guard case .idle = operation else { return false }
        session = nil
        currentSessionInstructions = nil
        externalSessions.removeAll()
        modelContainer = nil
        speculativeConfig = nil
        lastProcessedPromptTokenCount = nil
        lastModelLoadDuration = nil
        loadedModelBytes = nil
        generationTask = nil
        Memory.clearCache()
        return true
    }

    /// Trims cached Metal buffers and disposable external API sessions when entering background on iOS.
    func trimCacheForBackground() {
        externalSessions.removeAll()
        if case .idle = operation {
            Memory.clearCache()
        }
    }

    /// Responds to OS memory warnings by clearing Metal buffer caches and optionally unloading an idle model.
    func handleMemoryPressure(unloadIfIdle: Bool) -> Bool {
        externalSessions.removeAll()
        Memory.clearCache()
        if unloadIfIdle, case .idle = operation {
            return unload()
        }
        return false
    }

    /// Clears the conversation while keeping its model loaded.
    ///
    /// If generation is active, reset cancels it and waits for that session
    /// access to finish before replacing the session.
    func reset() async throws {
        switch operation {
        case .loading, .externalGenerating, .benchmarking, .resetting:
            throw LocalChatEngineError.operationInProgress
        case .idle, .generating:
            break
        }

        operation = .resetting
        defer { operation = .idle }

        if let generationTask {
            generationTask.cancel()
            await generationTask.value
        }

        if let modelContainer {
            let preservedParams = session?.generateParameters ?? modelContainer.defaultGenerateParameters
            session = ChatSession(
                modelContainer,
                speculativeDecoding: speculativeConfig,
                generateParameters: preservedParams,
                processing: Self.visionProcessing(for: modelKind)
            )
        } else {
            session = nil
        }
        currentSessionInstructions = nil
        lastProcessedPromptTokenCount = nil
        generationTask = nil
    }

    /// Rehydrates a saved transcript without regenerating its existing replies,
    /// reusing the live session's common-prefix KV cache whenever instructions match.
    func restore(history: [ChatMessage], instructions: String? = nil) async throws {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }

        let parameters = session?.generateParameters ?? modelContainer.defaultGenerateParameters
        let restoredMessages = try history.map { message -> Chat.Message in
            let role: Chat.Message.Role = message.role == .user ? .user : .assistant
            let images = message.role == .user ? try userImages(from: message.attachments ?? []) : []
            return Chat.Message(
                role: role,
                content: message.role == .user ? (message.modelPrompt ?? message.content) : message.content,
                images: images
            )
        }
        let rawTrimmed = instructions?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedInstructions = (rawTrimmed?.isEmpty == false) ? rawTrimmed : nil

        if let existingSession = session,
           currentSessionInstructions == normalizedInstructions {
            let forked = await existingSession.fork(history: restoredMessages)
            forked.generateParameters = parameters
            session = forked
        } else {
            session = ChatSession(
                modelContainer,
                instructions: normalizedInstructions,
                history: restoredMessages,
                speculativeDecoding: speculativeConfig,
                generateParameters: parameters,
                processing: Self.visionProcessing(for: modelKind)
            )
            currentSessionInstructions = normalizedInstructions
        }
        lastProcessedPromptTokenCount = nil
    }

    /// Silently pre-warms MLX computation graphs and Metal shaders with a 1-token disposable pass,
    /// using the active generation parameters so target KV-cache & speculative kernels compile eagerly.
    func warmUpLoadedModel(
        performanceProfile: MLXPerformanceProfile = .platformDefault,
        settings: GenerationSettings? = nil
    ) async {
        guard case .idle = operation, let modelContainer else { return }
        operation = .resetting
        defer {
            if case .resetting = operation {
                operation = .idle
            }
        }

        var warmParams = settings.map {
            Self.makeGenerateParameters(base: modelContainer.defaultGenerateParameters, settings: $0.sanitized)
        } ?? modelContainer.defaultGenerateParameters
        warmParams.maxTokens = 1
        warmParams.temperature = 0

        let warmSession = ChatSession(
            modelContainer,
            generateParameters: warmParams,
            additionalContext: ["enable_thinking": false]
        )
        do {
            try await withWiredBudget(for: performanceProfile) {
                for try await _ in warmSession.streamResponse(to: "hi") {
                    break
                }
            }
        } catch {
            // Silent best-effort warm-up: never fail model loading if interrupted.
        }
        await warmSession.synchronize()
    }

    /// Runs a deterministic, disposable benchmark on the currently loaded model without mutating chat history.
    func runBenchmark(
        modelName: String,
        settings: GenerationSettings,
        targetTokens: Int = 96
    ) async throws -> ModelBenchmarkResult {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }

        operation = .benchmarking
        defer {
            if case .benchmarking = operation {
                operation = .idle
            }
            generationTask = nil
        }

        let sanitized = settings.sanitized
        applyMemoryPolicy(for: sanitized.performanceProfile)
        var benchParams = Self.makeGenerateParameters(
            base: modelContainer.defaultGenerateParameters,
            settings: sanitized
        )
        benchParams.temperature = 0
        benchParams.seed = 42
        benchParams.maxTokens = min(max(targetTokens, 32), 256)

        Memory.peakMemory = 0

        let benchSession = ChatSession(
            modelContainer,
            instructions: "Be concise and technical.",
            speculativeDecoding: speculativeConfig,
            generateParameters: benchParams,
            additionalContext: ["enable_thinking": sanitized.enableThinking]
        )
        let benchmarkPrompt = """
        Summarize the architectural advantages of unified memory on Apple Silicon for quantized local language model inference, covering memory bandwidth, KV-cache quantization, and token streaming latency in a clear technical paragraph.
        """

        let clock = ContinuousClock()
        let startedAt = clock.now
        var firstOutputTime: TimeInterval?
        var promptTokenCount = 0
        var promptDuration: TimeInterval = 0
        var generatedTokenCount = 0
        var generateDuration: TimeInterval = 0
        var acceptanceRate: Double?

        try await withWiredBudget(for: sanitized.performanceProfile) {
            for try await event in benchSession.streamDetails(to: benchmarkPrompt) {
                try Task.checkCancellation()
                switch event {
                case .chunk(let chunk) where !chunk.isEmpty:
                    if firstOutputTime == nil {
                        firstOutputTime = Self.seconds(from: startedAt.duration(to: clock.now))
                    }
                case .reasoning(let thought) where !thought.isEmpty:
                    if firstOutputTime == nil {
                        firstOutputTime = Self.seconds(from: startedAt.duration(to: clock.now))
                    }
                case .info(let info):
                    promptTokenCount += info.promptTokenCount
                    promptDuration += info.promptTime
                    generatedTokenCount += info.generationTokenCount
                    generateDuration += info.generateTime
                    if let telemetry = info.speculativeDecodingTelemetry {
                        acceptanceRate = telemetry.acceptanceRate
                    }
                default:
                    break
                }
            }
        }

        let peakMemoryBytes = Memory.peakMemory
        let prefillTPS = promptTokenCount > 0 && promptDuration > 0
            ? Double(promptTokenCount) / promptDuration
            : nil
        let genTPS = generatedTokenCount > 0 && generateDuration > 0
            ? Double(generatedTokenCount) / generateDuration
            : nil

        return ModelBenchmarkResult(
            modelName: modelName,
            timeToFirstToken: firstOutputTime ?? (promptDuration > 0 ? promptDuration : nil),
            prefillTokensPerSecond: prefillTPS,
            generationTokensPerSecond: genTPS,
            promptTokenCount: promptTokenCount,
            generatedTokenCount: generatedTokenCount,
            modelMemoryBytes: loadedModelBytes,
            peakMemoryBytes: peakMemoryBytes > 0 ? peakMemoryBytes : nil,
            speculativeAcceptanceRate: acceptanceRate,
            completedAt: .now
        )
    }

    /// Cancels the active response and waits until it stops using the session.
    func stopGeneration() async {
        guard case .generating = operation, let generationTask else { return }
        generationTask.cancel()
        await generationTask.value
    }

    /// Returns only text emitted by the loaded model. Errors are propagated to
    /// the consumer; no fallback response is generated.
    func streamResponse(to prompt: String) throws -> AsyncThrowingStream<String, Error> {
        let updates = try streamResponse(to: prompt, settings: .default)
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()

        let task = Task {
            do {
                for try await update in updates {
                    if case .text(let value) = update {
                        continuation.yield(value)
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

    /// Applies validated sampling + MLX performance settings and streams text,
    /// reasoning traces, and final generation metrics.
    func streamResponse(
        to prompt: String,
        settings: GenerationSettings,
        images: [Data] = []
    ) throws -> AsyncThrowingStream<LocalChatEngineUpdate, Error> {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard let session, let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }

        let settings = settings.sanitized
        applyMemoryPolicy(for: settings.performanceProfile)

        var generateParameters = Self.makeGenerateParameters(
            base: modelContainer.defaultGenerateParameters,
            settings: settings
        )
        let (stream, continuation) = AsyncThrowingStream<LocalChatEngineUpdate, Error>.makeStream()
        generateParameters.prefill.progress = { processed, total in
            guard total > 0 else { return }
            continuation.yield(.prefillProgress(processed: processed, total: total))
        }
        session.additionalContext = ["enable_thinking": settings.enableThinking]
        session.generateParameters = generateParameters

        guard images.isEmpty || modelKind == .vision else {
            throw LocalChatEngineError.visionModelRequired
        }
        let userImages = try images.map { data in
            guard let image = CIImage(data: data) else {
                throw LocalChatEngineError.invalidVisionImage
            }
            return UserInput.Image.ciImage(image)
        }

        lastProcessedPromptTokenCount = nil
        operation = .generating
        Memory.peakMemory = 0
        let clock = ContinuousClock()
        let generationStartedAt = clock.now

        let task = Task {
            await generate(
                prompt: prompt,
                images: userImages,
                performanceProfile: settings.performanceProfile,
                stopSequences: settings.stopSequences,
                continuation: continuation,
                clock: clock,
                startedAt: generationStartedAt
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

    /// Generates a response for the localhost API, reusing the external session KV cache
    /// when the incoming transcript extends the previous turn by exact prefix.
    func streamExternalCompletion(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error> {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }
        guard !messages.isEmpty else {
            throw LocalChatEngineError.invalidExternalMessages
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
        var priorExactEntry: CachedExternalSession?
        if let exactIndex = externalSessions.firstIndex(where: {
            $0.modelContainerID == containerID
                && $0.instructions == joinedInstructions
                && $0.transcript == prefixConversation
        }) {
            let cached = externalSessions.remove(at: exactIndex)
            cached.session.generateParameters = generateParameters
            cached.session.additionalContext = ["enable_thinking": parameters.enableThinking]
            apiSession = cached.session
            priorExactEntry = cached
        } else if let prefixMatch = externalSessions.last(where: {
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

        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        operation = .externalGenerating
        let stopSequences = parameters.stopSequences
        let task = Task {
            var shouldRestoreExact = priorExactEntry != nil
            defer {
                if case .externalGenerating = operation {
                    operation = .idle
                }
                generationTask = nil
            }
            do {
                var replyBuffer = ""
                try await self.withWiredBudget(for: parameters.performanceProfile) {
                    var streamCompletedNaturally = true
                    for try await chunk in apiSession.streamResponse(to: lastPrompt) {
                        try Task.checkCancellation()
                        if !stopSequences.isEmpty {
                            let step = Self.applyStopSequences(
                                chunk: chunk,
                                accumulated: &replyBuffer,
                                stopSequences: stopSequences
                            )
                            if !step.emittedText.isEmpty {
                                continuation.yield(step.emittedText)
                            }
                            if step.didHitStop {
                                streamCompletedNaturally = false
                                break
                            }
                        } else {
                            replyBuffer.append(contentsOf: chunk)
                            continuation.yield(chunk)
                        }
                    }
                    await apiSession.synchronize()
                    if streamCompletedNaturally {
                        shouldRestoreExact = false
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
                    } else if let priorExactEntry {
                        shouldRestoreExact = false
                        self.externalSessions.append(priorExactEntry)
                    }
                }
                continuation.finish()
            } catch {
                await apiSession.synchronize()
                if shouldRestoreExact, let priorExactEntry {
                    self.externalSessions.append(priorExactEntry)
                }
                continuation.finish(throwing: error)
            }
        }
        generationTask = task
        continuation.onTermination = { @Sendable termination in
            if case .cancelled = termination {
                task.cancel()
            }
        }
        return stream
    }

    nonisolated static func applyStopSequences(
        chunk: String,
        accumulated: inout String,
        stopSequences: [String]
    ) -> (emittedText: String, didHitStop: Bool) {
        let previousCount = accumulated.count
        accumulated.append(contentsOf: chunk)
        for stop in stopSequences where !stop.isEmpty {
            if let range = accumulated.range(of: stop) {
                let clipped = String(accumulated[..<range.lowerBound])
                accumulated = clipped
                let emitted = clipped.count > previousCount
                    ? String(clipped.dropFirst(previousCount))
                    : ""
                return (emitted, true)
            }
        }
        return (chunk, false)
    }

    private static func makeGenerateParameters(
        base: GenerateParameters,
        settings: GenerationSettings
    ) -> GenerateParameters {
        var generateParameters = base
        generateParameters.temperature = Float(settings.temperature)
        generateParameters.topP = Float(settings.topP)
        generateParameters.maxTokens = settings.maxOutputTokens
        if let topK = settings.topK { generateParameters.topK = topK }
        if let minP = settings.minP { generateParameters.minP = Float(minP) }
        if let repetitionPenalty = settings.repetitionPenalty {
            generateParameters.repetitionPenalty = Float(repetitionPenalty)
            generateParameters.repetitionContextSize = settings.repetitionContextSize
        }
        if let presencePenalty = settings.presencePenalty {
            generateParameters.presencePenalty = Float(presencePenalty)
            generateParameters.presenceContextSize = settings.presenceContextSize
        }
        if let frequencyPenalty = settings.frequencyPenalty {
            generateParameters.frequencyPenalty = Float(frequencyPenalty)
            generateParameters.frequencyContextSize = settings.frequencyContextSize
        }
        if let seed = settings.seed { generateParameters.seed = seed }

        // MLX prefill and KV-cache optimizations (step down prefill chunk under thermal pressure)
        let isThermallyConstrained = PlatformRuntimeMonitor.isConstrainedThermalState(ProcessInfo.processInfo.thermalState)
        generateParameters.prefill.stepSize = isThermallyConstrained
            ? min(settings.effectivePrefillStepSize, 256)
            : settings.effectivePrefillStepSize
        if let maxKVSize = settings.effectiveMaxKVSize {
            generateParameters.maxKVSize = maxKVSize
        }
        if let kvScheme = settings.effectiveKVScheme, !kvScheme.isEmpty {
            generateParameters.kvScheme = kvScheme
        } else if let kvBits = settings.effectiveKVBits {
            generateParameters.kvBits = kvBits
        }
        return generateParameters
    }

    private func generate(
        prompt: String,
        images: [UserInput.Image],
        performanceProfile: MLXPerformanceProfile,
        stopSequences: [String],
        continuation: AsyncThrowingStream<LocalChatEngineUpdate, Error>.Continuation,
        clock: ContinuousClock,
        startedAt generationStartedAt: ContinuousClock.Instant
    ) async {
        defer {
            if case .generating = operation {
                operation = .idle
            }
            generationTask = nil
            if let session {
                session.generateParameters.prefill.progress = nil
            }
        }

        guard let session, let modelContainer else {
            continuation.finish(throwing: LocalChatEngineError.modelNotLoaded)
            return
        }

        var firstOutputTime: TimeInterval?
        var modelPromptTime: TimeInterval?
        var modelPromptTokens = 0
        var modelCachedPromptTokens = 0
        var modelTokenCount = 0
        var modelReasoningTokens: Int?
        var modelGenerationDuration: TimeInterval = 0
        var speculativeAcceptanceRate: Double?
        var receivedModelMetrics = false
        var processedPromptTokenCount: Int?
        var generatedText = ""

        func buildMetrics(endedAt: ContinuousClock.Instant) async -> GenerationMetrics? {
            let peakMemoryBytes = Memory.peakMemory
            if receivedModelMetrics {
                return GenerationMetrics(
                    timeToFirstToken: firstOutputTime ?? modelPromptTime,
                    generatedTokenCount: modelTokenCount,
                    generationDuration: modelGenerationDuration,
                    tokenCountSource: .model,
                    promptTokenCount: modelPromptTokens,
                    cachedPromptTokenCount: modelCachedPromptTokens,
                    promptDuration: modelPromptTime,
                    peakMemoryBytes: peakMemoryBytes,
                    reasoningTokenCount: modelReasoningTokens,
                    speculativeAcceptanceRate: speculativeAcceptanceRate
                )
            } else if !generatedText.isEmpty {
                return await estimatedMetrics(
                    for: generatedText,
                    modelContainer: modelContainer,
                    generationDuration: Self.seconds(
                        from: generationStartedAt.duration(to: endedAt)
                    ),
                    firstOutputTime: firstOutputTime,
                    peakMemoryBytes: peakMemoryBytes
                )
            }
            return nil
        }

        do {
            try await withWiredBudget(for: performanceProfile) {
                var didHitStop = false
                for try await generation in session.streamDetails(to: prompt, images: images) {
                    try Task.checkCancellation()
                    switch generation {
                    case .chunk(let chunk):
                        if !chunk.isEmpty {
                            if firstOutputTime == nil {
                                firstOutputTime = Self.seconds(
                                    from: generationStartedAt.duration(to: clock.now)
                                )
                            }
                            if !stopSequences.isEmpty {
                                let step = Self.applyStopSequences(
                                    chunk: chunk,
                                    accumulated: &generatedText,
                                    stopSequences: stopSequences
                                )
                                if !step.emittedText.isEmpty {
                                    continuation.yield(.text(step.emittedText))
                                }
                                if step.didHitStop {
                                    didHitStop = true
                                }
                            } else {
                                generatedText.append(contentsOf: chunk)
                                continuation.yield(.text(chunk))
                            }
                        }

                    case .reasoning(let thought):
                        if !thought.isEmpty {
                            if firstOutputTime == nil {
                                firstOutputTime = Self.seconds(
                                    from: generationStartedAt.duration(to: clock.now)
                                )
                            }
                            continuation.yield(.reasoning(thought))
                        }

                    case .toolCall, .rejectedToolCall:
                        if firstOutputTime == nil {
                            firstOutputTime = Self.seconds(
                                from: generationStartedAt.duration(to: clock.now)
                            )
                        }

                    case .info(let info):
                        receivedModelMetrics = true
                        modelTokenCount += info.generationTokenCount
                        modelGenerationDuration += info.generateTime
                        modelPromptTokens += info.promptTokenCount
                        modelCachedPromptTokens += info.cachedPromptTokenCount
                        processedPromptTokenCount = info.totalPromptTokenCount
                        if let reasoningTokens = info.reasoningTokenCount {
                            modelReasoningTokens = (modelReasoningTokens ?? 0) + reasoningTokens
                        }
                        if let telemetry = info.speculativeDecodingTelemetry {
                            speculativeAcceptanceRate = telemetry.acceptanceRate
                        }
                        modelPromptTime = (modelPromptTime ?? 0) + info.promptTime

                    case .steering:
                        break
                    }
                    if didHitStop {
                        break
                    }
                }
            }
            try Task.checkCancellation()

            if let metrics = await buildMetrics(endedAt: clock.now) {
                continuation.yield(.metrics(metrics))
            }
            if let count = processedPromptTokenCount {
                lastProcessedPromptTokenCount = count
                continuation.yield(.contextTokens(count))
            }
            continuation.finish()
        } catch {
            if let metrics = await buildMetrics(endedAt: clock.now) {
                continuation.yield(.metrics(metrics))
            }
            if let count = processedPromptTokenCount {
                lastProcessedPromptTokenCount = count
                continuation.yield(.contextTokens(count))
            }
            continuation.finish(throwing: error)
        }
    }

    private func userImages(from attachments: [DocumentAttachment]) throws -> [UserInput.Image] {
        guard modelKind == .vision else { return [] }
        return try attachments.compactMap { attachment in
            guard attachment.format == .image, let data = attachment.imageData else { return nil }
            guard let image = CIImage(data: data) else {
                throw LocalChatEngineError.invalidVisionImage
            }
            return UserInput.Image.ciImage(image, label: attachment.fileName)
        }
    }

    private func estimatedMetrics(
        for text: String,
        modelContainer: ModelContainer,
        generationDuration totalDuration: TimeInterval,
        firstOutputTime: TimeInterval?,
        peakMemoryBytes: Int?
    ) async -> GenerationMetrics {
        let tokenCount = await modelContainer.encode(text).count
        let generationDuration = max(totalDuration - (firstOutputTime ?? 0), 0)
        return GenerationMetrics(
            timeToFirstToken: firstOutputTime,
            generatedTokenCount: tokenCount,
            generationDuration: generationDuration,
            tokenCountSource: .tokenizerEstimate,
            peakMemoryBytes: peakMemoryBytes
        )
    }

    private nonisolated static func directoryModelWeightBytes(at directoryURL: URL) -> Int {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        return entries.reduce(0) { total, url in
            let ext = url.pathExtension.lowercased()
            guard ext == "safetensors" || ext == "mlx" || ext == "npz" else { return total }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + size
        }
    }

    private nonisolated static func seconds(from duration: Duration) -> TimeInterval {
        let components = duration.components
        return Double(components.seconds)
            + Double(components.attoseconds) / 1_000_000_000_000_000_000
    }
}

nonisolated enum LocalChatEngineUpdate: Sendable {
    case text(String)
    case reasoning(String)
    case prefillProgress(processed: Int, total: Int)
    case metrics(GenerationMetrics)
    case contextTokens(Int)
}

private enum LocalChatEngineError: LocalizedError, Sendable {
    case modelNotLoaded
    case operationInProgress
    case invalidVisionImage
    case visionModelRequired
    case invalidExternalMessages
    case externalRequestMustEndWithUser
    case unsupportedExternalRole(String)

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            String(localized: "Load a local model before starting a conversation.")
        case .operationInProgress:
            String(localized: "The model is loading, resetting, benchmarking, or generating. Try again when it finishes.")
        case .invalidVisionImage:
            String(localized: "An attached image could not be decoded for local vision.")
        case .visionModelRequired:
            String(localized: "Choose a vision model to send image pixels. Text models can use only extracted text.")
        case .invalidExternalMessages:
            String(localized: "The local API request contains an empty or misplaced message.")
        case .externalRequestMustEndWithUser:
            String(localized: "The local API request must end with a user message.")
        case .unsupportedExternalRole(let role):
            String(localized: "The local API doesn't support the message role \(role). Use system, user, or assistant.")
        }
    }
}
