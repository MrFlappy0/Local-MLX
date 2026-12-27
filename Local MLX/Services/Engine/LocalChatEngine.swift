import CoreImage
import Foundation
import FoundationModels
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers

/// Owns one model container and one conversation session.
///
/// `ChatSession` is not thread-safe. All session access stays on this actor, and
/// load, reset, benchmark, and generation operations are mutually exclusive.
actor LocalChatEngine {
    enum Operation {
        case idle
        case loading
        case generating
        case externalGenerating
        case benchmarking
        case resetting
    }

    struct CachedExternalSession {
        let modelContainerID: ObjectIdentifier
        let instructions: String?
        let transcript: [LocalAPIMessage]
        let session: ChatSession
    }

    var operation = Operation.idle
    var modelContainer: ModelContainer?
    private var modelKind: LocalModelKind = .text
    var session: ChatSession?
    /// Non-nil while the Apple on-device model is the loaded model; no MLX container exists then.
    var appleConversation: AppleModelConversation?
    private var currentSessionInstructions: String?
    var speculativeConfig: SpeculativeDecodingConfig?
    var externalSessions: [CachedExternalSession] = []
    static let maxCachedExternalSessions = 3
    var lastProcessedPromptTokenCount: Int?
    var lastModelLoadDuration: TimeInterval?
    var loadedModelBytes: Int?
    var generationTask: Task<Void, Never>?
    private var isSessionCacheDirty = false
    private var idleTrimTask: Task<Void, Never>?

    /// How long the engine stays quiet before MLX's free buffers go back to the system.
    nonisolated static func idleCacheTrimDelay(isMobile: Bool) -> Duration {
        .seconds(isMobile ? 60 : 180)
    }

    /// Whether the live session can be forked for this history instead of reading it all again.
    ///
    /// - Instructions may carry addenda (skills, memories, tools) after the conversation's own;
    ///   `setInstructions` replaces them before the next reply, and `ChatSession` matches tokens.
    /// - An empty history must not fork: `fork(history: [])` continues the current conversation.
    nonisolated static func canReuseSessionCache(
        sessionInstructions: String?,
        for instructions: String?,
        historyIsEmpty: Bool
    ) -> Bool {
        guard !historyIsEmpty else { return false }
        guard let instructions else { return true }
        guard let sessionInstructions else { return false }
        return sessionInstructions == instructions || sessionInstructions.hasPrefix(instructions + "\n\n")
    }

    /// Restarts the countdown that releases MLX's buffer cache. The model and its KV cache stay.
    func scheduleIdleCacheTrim() {
        idleTrimTask?.cancel()
        let delay = Self.idleCacheTrimDelay(isMobile: AppleSiliconHardwareProfile.current.isMobileDevice)
        idleTrimTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            await self?.trimIdleCache()
        }
    }

    private func trimIdleCache() {
        guard case .idle = operation else { return }
        // An idle API client pays for its history again rather than hold memory for it.
        externalSessions.removeAll()
        MLXDeviceGate.clearCache()
    }

    /// Computes a safe, model-aware Metal wired-memory budget for the active Apple Silicon / iPhone hardware and profile.
    nonisolated static func wiredLimitBytes(
        for profile: MLXPerformanceProfile,
        recommendedMaxBytes: Int? = MLXDeviceGate.maxRecommendedWorkingSetBytes(),
        hardwareProfile: AppleSiliconHardwareProfile = .current,
        loadedModelBytes: Int? = nil
    ) -> Int {
        let resolvedProfile = profile.resolved(hardware: hardwareProfile)
        let rawMax = recommendedMaxBytes.flatMap { $0 > 0 ? $0 : nil }
            ?? Int(min(hardwareProfile.physicalMemoryBytes, UInt64(Int.max)))
        let fraction = AppleSiliconHardwareProfile.recommendedWiredFraction(
            for: resolvedProfile,
            isMobile: hardwareProfile.isMobileDevice,
            physicalMemoryBytes: hardwareProfile.physicalMemoryBytes
        )
        let profileCap = Int(Double(rawMax) * fraction)
        let minimumFloor = hardwareProfile.isMobileDevice ? 256 * 1_024 * 1_024 : 512 * 1_024 * 1_024

        let target: Int
        if let loadedModelBytes, loadedModelBytes > 0 {
            let kvHeadroomBytes: Int
            if hardwareProfile.isMobileDevice {
                kvHeadroomBytes = (resolvedProfile == .maxPerformance || resolvedProfile == .balanced)
                    ? 256 * 1_024 * 1_024
                    : 128 * 1_024 * 1_024
            } else {
                switch resolvedProfile {
                case .maxPerformance:
                    kvHeadroomBytes = 1_536 * 1_024 * 1_024
                case .balanced:
                    kvHeadroomBytes = 1_024 * 1_024 * 1_024
                case .energyEfficient, .lowMemory, .automatic:
                    kvHeadroomBytes = 512 * 1_024 * 1_024
                }
            }
            let modelBudget = Int(Double(loadedModelBytes) * 1.45) + kvHeadroomBytes
            target = min(profileCap, max(modelBudget, min(minimumFloor, rawMax)))
        } else {
            target = profileCap
        }

        return min(max(target, min(minimumFloor, rawMax)), rawMax)
    }

    func withWiredBudget<R>(
        for profile: MLXPerformanceProfile,
        _ body: () async throws -> R
    ) async rethrows -> R {
        let resolvedProfile = profile.resolved()
        var wiredBytes = Self.wiredLimitBytes(
            for: resolvedProfile,
            loadedModelBytes: loadedModelBytes
        )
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
        let resolvedProfile = profile.resolved()
        if let maxRecommended = MLXDeviceGate.maxRecommendedWorkingSetBytes(), maxRecommended > 0 {
            let target = Int(Double(maxRecommended) * resolvedProfile.cacheLimitFraction)
            let floor = AppleSiliconHardwareProfile.current.isMobileDevice ? 128 * 1_024 * 1_024 : 256 * 1_024 * 1_024
            let bounded = min(max(target, min(floor, maxRecommended)), maxRecommended)
            MLXDeviceGate.setCacheLimit(bounded)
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
        // MLX does not throw when it finds no GPU: it crashes.
        guard MLXDeviceGate.hasMetalDevice else {
            throw LocalChatEngineError.unsupportedDevice
        }

        operation = .loading
        defer { operation = .idle }

        // Release the previous session and clear MLX cache buffers before loading another large model.
        appleConversation = nil
        session = nil
        currentSessionInstructions = nil
        externalSessions.removeAll()
        modelContainer = nil
        speculativeConfig = nil
        lastProcessedPromptTokenCount = nil
        loadedModelBytes = nil
        lastModelLoadDuration = nil
        isSessionCacheDirty = false
        MLXDeviceGate.clearCache()
        applyMemoryPolicy(for: performanceProfile)

        // Measured after the previous model was released. Loading past it gets the app stopped.
        if let available = MLXDeviceGate.availableProcessMemoryBytes {
            let weights = ModelLoadingGuardrail.weightBytes(at: directoryURL)
            if weights >= available {
                throw LocalChatEngineError.notEnoughMemory(weightBytes: weights, availableBytes: available)
            }
        }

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

    /// Selects the built-in Apple model, releasing any MLX model. Nothing is downloaded.
    func loadAppleModel() throws {
        let availability = AppleModelAvailability.current
        guard availability == .available else {
            throw AppleModelError.unavailable(availability)
        }
        guard unload() else {
            throw LocalChatEngineError.operationInProgress
        }
        appleConversation = AppleModelConversation()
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
        if appleConversation != nil {
            appleConversation?.instructions = AppleModelConversation.normalized(instructions)
            return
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
        // MLXDeviceGate returns neutral values on the Simulator, which has no
        // Metal compute device for MLX.
        MLXMemorySnapshot(
            activeBytes: MLXDeviceGate.activeMemory,
            cacheBytes: MLXDeviceGate.cacheMemory,
            peakBytes: MLXDeviceGate.peakMemory,
            recommendedMaxBytes: MLXDeviceGate.maxRecommendedWorkingSetBytes(),
            modelBytes: loadedModelBytes
        )
    }

    /// Releases the active session only when the engine is idle. No model files
    /// or conversation data are touched. `false` means generation, loading, or
    /// another model operation still owns the container.
    func unload() -> Bool {
        guard case .idle = operation else { return false }
        appleConversation = nil
        session = nil
        currentSessionInstructions = nil
        externalSessions.removeAll()
        modelContainer = nil
        speculativeConfig = nil
        lastProcessedPromptTokenCount = nil
        lastModelLoadDuration = nil
        loadedModelBytes = nil
        generationTask = nil
        isSessionCacheDirty = false
        idleTrimTask?.cancel()
        idleTrimTask = nil
        MLXDeviceGate.clearCache()
        return true
    }

    /// Trims cached Metal buffers and disposable external API sessions when entering background on iOS.
    func trimCacheForBackground() {
        externalSessions.removeAll()
        if case .idle = operation {
            MLXDeviceGate.clearCache()
        }
    }

    /// Responds to OS memory warnings by clearing Metal buffer caches and optionally unloading an idle model.
    func handleMemoryPressure(unloadIfIdle: Bool) -> Bool {
        externalSessions.removeAll()
        MLXDeviceGate.clearCache()
        // The Apple model holds no app memory, so there is nothing to release.
        if unloadIfIdle, appleConversation == nil, case .idle = operation {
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
        if appleConversation != nil {
            appleConversation = AppleModelConversation()
        }
        currentSessionInstructions = nil
        lastProcessedPromptTokenCount = nil
        generationTask = nil
        isSessionCacheDirty = false
    }

    /// Rehydrates a saved transcript without regenerating its existing replies,
    /// reusing the live session's common-prefix KV cache whenever the conversation's instructions
    /// match and the session cache was not dirtied by cancellation, error, or early stop.
    func restore(history: [ChatMessage], instructions: String? = nil) async throws {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        if appleConversation != nil {
            appleConversation = AppleModelConversation(history: history, instructions: instructions)
            lastProcessedPromptTokenCount = nil
            return
        }
        guard let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }

        operation = .resetting
        defer {
            if case .resetting = operation {
                operation = .idle
            }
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

        if !isSessionCacheDirty,
           let existingSession = session,
           Self.canReuseSessionCache(
               sessionInstructions: currentSessionInstructions,
               for: normalizedInstructions,
               historyIsEmpty: restoredMessages.isEmpty
           ) {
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
        isSessionCacheDirty = false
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
            speculativeDecoding: speculativeConfig,
            generateParameters: warmParams,
            processing: Self.visionProcessing(for: modelKind),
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
        scheduleIdleCacheTrim()
    }

    /// Cancels the active response and waits until it stops using the session.
    func stopGeneration() async {
        guard case .generating = operation, let generationTask else { return }
        generationTask.cancel()
        await generationTask.value
    }

    /// Cancels an active external API completion and waits until synchronization completes.
    func stopExternalGeneration() async {
        guard case .externalGenerating = operation, let generationTask else { return }
        generationTask.cancel()
        await generationTask.value
    }

    /// Returns only text emitted by the loaded model. Errors are propagated to
    /// the consumer; no fallback response is generated.
    func streamResponse(
        to prompt: String,
        settings: GenerationSettings,
        images: [Data] = []
    ) throws -> AsyncThrowingStream<LocalChatEngineUpdate, Error> {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        if let appleConversation {
            guard images.isEmpty else {
                throw LocalChatEngineError.visionModelRequired
            }
            return streamAppleResponse(to: prompt, settings: settings.sanitized, conversation: appleConversation)
        }
        guard let session, let modelContainer else {
            throw LocalChatEngineError.modelNotLoaded
        }
        guard images.isEmpty || modelKind == .vision else {
            throw LocalChatEngineError.visionModelRequired
        }
        let userImages = try images.map { data in
            guard let image = CIImage(data: data) else {
                throw LocalChatEngineError.invalidVisionImage
            }
            return UserInput.Image.ciImage(image)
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

        lastProcessedPromptTokenCount = nil
        operation = .generating
        MLXDeviceGate.resetPeakMemory()
        let clock = ContinuousClock()
        let generationStartedAt = clock.now

        let task = Task {
            await generate(
                prompt: prompt,
                images: userImages,
                performanceProfile: settings.performanceProfile,
                stopSequences: settings.stopSequences,
                maxOutputTokens: settings.maxOutputTokens,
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

    static func makeGenerateParameters(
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
        maxOutputTokens: Int,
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
            scheduleIdleCacheTrim()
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
        generatedText.reserveCapacity(min(maxOutputTokens * 4, 16_384))

        func buildMetrics(endedAt: ContinuousClock.Instant) async -> GenerationMetrics? {
            let peakMemoryBytes = MLXDeviceGate.peakMemory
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

        let useStopFilter = !stopSequences.isEmpty
        var stopFilter = StopSequenceFilter(stopSequences: stopSequences)
        var didHitStop = false

        MLXDeviceGate.resetPeakMemory()

        do {
            try await withWiredBudget(for: performanceProfile) {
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
                            if useStopFilter {
                                let step = stopFilter.push(chunk)
                                if !step.emitted.isEmpty {
                                    generatedText.append(contentsOf: step.emitted)
                                    continuation.yield(.text(step.emitted))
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
                if useStopFilter && !didHitStop {
                    let tail = stopFilter.flush()
                    if !tail.isEmpty {
                        generatedText.append(contentsOf: tail)
                        continuation.yield(.text(tail))
                    }
                }
            }
            try Task.checkCancellation()

            if didHitStop {
                isSessionCacheDirty = true
                await session.synchronize()
            }

            if let metrics = await buildMetrics(endedAt: clock.now) {
                continuation.yield(.metrics(metrics))
            }
            if let count = processedPromptTokenCount {
                lastProcessedPromptTokenCount = count
                continuation.yield(.contextTokens(count))
            }
            let finishReason: LocalGenerationFinishReason
            if didHitStop {
                finishReason = .stopSequence
            } else if receivedModelMetrics, modelTokenCount >= maxOutputTokens {
                finishReason = .length
            } else {
                finishReason = .stop
            }
            continuation.yield(.finished(finishReason))
            continuation.finish()
        } catch {
            isSessionCacheDirty = true
            await session.synchronize()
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

    nonisolated static func seconds(from duration: Duration) -> TimeInterval {
        let components = duration.components
        return Double(components.seconds)
            + Double(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
