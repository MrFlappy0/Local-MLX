import CoreImage
import Foundation
import FoundationModels
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers

/// Gate for direct MLX `Memory` and `GPU` calls. The iOS Simulator has no Metal
/// compute device, and touching one there crashes in `mlx::core::metal::Device`,
/// so those calls return neutral values on the Simulator and run unchanged on devices.
nonisolated enum MLXDeviceGate {
    static var hasMetalDevice: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }

    static var activeMemory: Int { hasMetalDevice ? Memory.activeMemory : 0 }
    static var cacheMemory: Int { hasMetalDevice ? Memory.cacheMemory : 0 }
    static var peakMemory: Int { hasMetalDevice ? Memory.peakMemory : 0 }

    static func maxRecommendedWorkingSetBytes() -> Int? {
        hasMetalDevice ? GPU.maxRecommendedWorkingSetBytes() : nil
    }

    static func clearCache() {
        guard hasMetalDevice else { return }
        Memory.clearCache()
    }

    static func resetPeakMemory() {
        guard hasMetalDevice else { return }
        Memory.peakMemory = 0
    }

    static func setCacheLimit(_ bytes: Int) {
        guard hasMetalDevice else { return }
        Memory.cacheLimit = bytes
    }
}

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
    let firstVisibleTokenTime: TimeInterval?
    let prefillTokensPerSecond: Double?
    let generationTokensPerSecond: Double?
    let wallGenerationTokensPerSecond: Double?
    let promptTokenCount: Int
    let generatedTokenCount: Int
    let reasoningTokenCount: Int?
    let modelMemoryBytes: Int?
    let peakMemoryBytes: Int?
    let activeMemoryBytes: Int?
    let cacheMemoryBytes: Int?
    let speculativeAcceptanceRate: Double?
    let completedAt: Date
    let performanceProfile: MLXPerformanceProfile
    let loadDuration: TimeInterval?
    let decodeDuration: TimeInterval?
    let wallDecodeDuration: TimeInterval?
    let totalDuration: TimeInterval?
    let isWarmRun: Bool
    let isDebugBuild: Bool
    let thermalStateLabel: String

    init(
        modelName: String,
        timeToFirstToken: TimeInterval?,
        firstVisibleTokenTime: TimeInterval? = nil,
        prefillTokensPerSecond: Double?,
        generationTokensPerSecond: Double?,
        wallGenerationTokensPerSecond: Double? = nil,
        promptTokenCount: Int,
        generatedTokenCount: Int,
        reasoningTokenCount: Int? = nil,
        modelMemoryBytes: Int?,
        peakMemoryBytes: Int?,
        activeMemoryBytes: Int? = nil,
        cacheMemoryBytes: Int? = nil,
        speculativeAcceptanceRate: Double?,
        completedAt: Date,
        performanceProfile: MLXPerformanceProfile = .balanced,
        loadDuration: TimeInterval? = nil,
        decodeDuration: TimeInterval? = nil,
        wallDecodeDuration: TimeInterval? = nil,
        totalDuration: TimeInterval? = nil,
        isWarmRun: Bool = true,
        isDebugBuild: Bool = {
            #if DEBUG
            return true
            #else
            return false
            #endif
        }(),
        thermalStateLabel: String = "Nominal"
    ) {
        self.modelName = modelName
        self.timeToFirstToken = timeToFirstToken
        self.firstVisibleTokenTime = firstVisibleTokenTime
        self.prefillTokensPerSecond = prefillTokensPerSecond
        self.generationTokensPerSecond = generationTokensPerSecond
        self.wallGenerationTokensPerSecond = wallGenerationTokensPerSecond
        self.promptTokenCount = promptTokenCount
        self.generatedTokenCount = generatedTokenCount
        self.reasoningTokenCount = reasoningTokenCount
        self.modelMemoryBytes = modelMemoryBytes
        self.peakMemoryBytes = peakMemoryBytes
        self.activeMemoryBytes = activeMemoryBytes
        self.cacheMemoryBytes = cacheMemoryBytes
        self.speculativeAcceptanceRate = speculativeAcceptanceRate
        self.completedAt = completedAt
        self.performanceProfile = performanceProfile
        self.loadDuration = loadDuration
        self.decodeDuration = decodeDuration
        self.wallDecodeDuration = wallDecodeDuration
        self.totalDuration = totalDuration
        self.isWarmRun = isWarmRun
        self.isDebugBuild = isDebugBuild
        self.thermalStateLabel = thermalStateLabel
    }
}

nonisolated struct BenchmarkSuiteSummary: Equatable, Sendable {
    let runs: [ModelBenchmarkResult]
    let medianGenerationTPS: Double?
    let peakGenerationTPS: Double?
    let medianPrefillTPS: Double?
    let medianTTFT: TimeInterval?
    let peakMemoryBytes: Int?

    static func summarize(_ runs: [ModelBenchmarkResult]) -> BenchmarkSuiteSummary {
        let genRates = runs.compactMap(\.generationTokensPerSecond).filter { $0.isFinite && $0 > 0 }
        let prefillRates = runs.compactMap(\.prefillTokensPerSecond).filter { $0.isFinite && $0 > 0 }
        let ttfts = runs.compactMap(\.timeToFirstToken).filter { $0.isFinite && $0 >= 0 }
        let peaks = runs.compactMap(\.peakMemoryBytes).filter { $0 > 0 }
        return BenchmarkSuiteSummary(
            runs: runs,
            medianGenerationTPS: median(genRates),
            peakGenerationTPS: genRates.max(),
            medianPrefillTPS: median(prefillRates),
            medianTTFT: median(ttfts),
            peakMemoryBytes: peaks.max()
        )
    }

    private static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2.0
        }
        return sorted[mid]
    }
}

nonisolated enum LocalGenerationFinishReason: String, Equatable, Sendable {
    case stop
    case stopSequence = "stop_sequence"
    case length
    case cancelled
}

nonisolated enum LocalExternalCompletionEvent: Sendable {
    case text(String)
    case completed(finishReason: String, promptTokens: Int?, completionTokens: Int?)
}

/// Stateful cross-chunk stop sequence filter that holds back potential partial stop-sequence
/// suffixes until either a full match is confirmed (suppressing it) or a mismatch proves safety.
nonisolated struct StopSequenceFilter: Sendable {
    private let stopSequences: [String]
    private let maxStopLength: Int
    private var pendingBuffer = ""
    private(set) var didHitStop = false

    init(stopSequences: [String]) {
        var unique: [String] = []
        var seen: Set<String> = []
        for seq in stopSequences where !seq.isEmpty {
            if seen.insert(seq).inserted {
                unique.append(seq)
            }
        }
        self.stopSequences = unique
        self.maxStopLength = unique.map(\.count).max() ?? 0
    }

    mutating func push(_ chunk: String) -> (emitted: String, didHitStop: Bool) {
        if didHitStop { return ("", true) }
        guard !stopSequences.isEmpty else { return (chunk, false) }
        guard !chunk.isEmpty else { return ("", false) }

        pendingBuffer.append(contentsOf: chunk)

        var earliestRange: Range<String.Index>?
        for stop in stopSequences {
            if let range = pendingBuffer.range(of: stop) {
                if let current = earliestRange {
                    if range.lowerBound < current.lowerBound {
                        earliestRange = range
                    }
                } else {
                    earliestRange = range
                }
            }
        }

        if let earliestRange {
            let emitted = String(pendingBuffer[..<earliestRange.lowerBound])
            pendingBuffer.removeAll(keepingCapacity: false)
            didHitStop = true
            return (emitted, true)
        }

        let maxHoldback = min(pendingBuffer.count, max(maxStopLength - 1, 0))
        var holdback = 0
        if maxHoldback > 0 {
            for length in stride(from: maxHoldback, through: 1, by: -1) {
                let suffixStart = pendingBuffer.index(pendingBuffer.endIndex, offsetBy: -length)
                let suffix = pendingBuffer[suffixStart...]
                if stopSequences.contains(where: { $0.hasPrefix(suffix) }) {
                    holdback = length
                    break
                }
            }
        }

        if holdback == 0 {
            let emitted = pendingBuffer
            pendingBuffer.removeAll(keepingCapacity: true)
            return (emitted, false)
        }

        let splitIndex = pendingBuffer.index(pendingBuffer.endIndex, offsetBy: -holdback)
        let emitted = String(pendingBuffer[..<splitIndex])
        pendingBuffer = String(pendingBuffer[splitIndex...])
        return (emitted, false)
    }

    mutating func flush() -> String {
        guard !didHitStop else {
            pendingBuffer.removeAll(keepingCapacity: false)
            return ""
        }
        let tail = pendingBuffer
        pendingBuffer.removeAll(keepingCapacity: false)
        return tail
    }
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
    /// Non-nil while the Apple on-device model is the loaded model; no MLX container exists then.
    private var appleConversation: AppleModelConversation?
    private var currentSessionInstructions: String?
    private var speculativeConfig: SpeculativeDecodingConfig?
    private var externalSessions: [CachedExternalSession] = []
    private static let maxCachedExternalSessions = 3
    private var lastProcessedPromptTokenCount: Int?
    private var lastModelLoadDuration: TimeInterval?
    private var loadedModelBytes: Int?
    private var generationTask: Task<Void, Never>?
    private var isSessionCacheDirty = false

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

    private func withWiredBudget<R>(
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
    /// reusing the live session's common-prefix KV cache whenever instructions match
    /// and the session cache was not dirtied by cancellation, error, or early stop.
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
    }

    /// Runs a deterministic, disposable benchmark on the currently loaded model without mutating chat history.
    func runBenchmark(
        modelName: String,
        settings: GenerationSettings,
        targetTokens: Int = 96,
        isWarmRun: Bool = true,
        prompt: String? = nil,
        instructions: String? = nil
    ) async throws -> ModelBenchmarkResult {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard appleConversation == nil else {
            throw AppleModelError.unsupportedFeature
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

        return try await executeBenchmark(
            modelContainer: modelContainer,
            modelName: modelName,
            settings: settings,
            targetTokens: targetTokens,
            isWarmRun: isWarmRun,
            prompt: prompt,
            instructions: instructions
        )
    }

    /// Runs a multi-iteration benchmark suite (cold/warm runs) and computes median and peak statistics.
    func runBenchmarkSuite(
        modelName: String,
        settings: GenerationSettings,
        runs: Int = 3,
        targetTokens: Int = 96,
        prompt: String? = nil,
        instructions: String? = nil
    ) async throws -> BenchmarkSuiteSummary {
        guard case .idle = operation else {
            throw LocalChatEngineError.operationInProgress
        }
        guard appleConversation == nil else {
            throw AppleModelError.unsupportedFeature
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

        let count = min(max(runs, 1), 10)
        var results: [ModelBenchmarkResult] = []
        results.reserveCapacity(count)
        for index in 0..<count {
            try Task.checkCancellation()
            let runResult = try await executeBenchmark(
                modelContainer: modelContainer,
                modelName: modelName,
                settings: settings,
                targetTokens: targetTokens,
                isWarmRun: index > 0,
                prompt: prompt,
                instructions: instructions
            )
            results.append(runResult)
        }
        return BenchmarkSuiteSummary.summarize(results)
    }

    private func executeBenchmark(
        modelContainer: ModelContainer,
        modelName: String,
        settings: GenerationSettings,
        targetTokens: Int,
        isWarmRun: Bool,
        prompt: String? = nil,
        instructions: String? = nil
    ) async throws -> ModelBenchmarkResult {
        let sanitized = settings.sanitized
        applyMemoryPolicy(for: sanitized.performanceProfile)
        var benchParams = Self.makeGenerateParameters(
            base: modelContainer.defaultGenerateParameters,
            settings: sanitized
        )
        benchParams.temperature = 0
        benchParams.seed = 42
        benchParams.maxTokens = min(max(targetTokens, 32), 2_048)

        MLXDeviceGate.resetPeakMemory()

        let benchSession = ChatSession(
            modelContainer,
            instructions: instructions ?? "Be concise and technical.",
            speculativeDecoding: speculativeConfig,
            generateParameters: benchParams,
            additionalContext: ["enable_thinking": sanitized.enableThinking]
        )
        let benchmarkPrompt = prompt ?? """
        Summarize the architectural advantages of unified memory on Apple Silicon for quantized local language model inference, covering memory bandwidth, KV-cache quantization, and token streaming latency in a clear technical paragraph.
        """

        let clock = ContinuousClock()
        let startedAt = clock.now
        var firstOutputInstant: ContinuousClock.Instant?
        var firstOutputTime: TimeInterval?
        var firstVisibleTokenTime: TimeInterval?
        var lastTokenInstant: ContinuousClock.Instant?
        var promptTokenCount = 0
        var promptDuration: TimeInterval = 0
        var generatedTokenCount = 0
        var reasoningTokenCount: Int?
        var generateDuration: TimeInterval = 0
        var acceptanceRate: Double?

        try await withWiredBudget(for: sanitized.performanceProfile) {
            for try await event in benchSession.streamDetails(to: benchmarkPrompt) {
                try Task.checkCancellation()
                let now = clock.now
                switch event {
                case .chunk(let chunk) where !chunk.isEmpty:
                    if firstOutputInstant == nil {
                        firstOutputInstant = now
                        firstOutputTime = Self.seconds(from: startedAt.duration(to: now))
                    }
                    if firstVisibleTokenTime == nil {
                        firstVisibleTokenTime = Self.seconds(from: startedAt.duration(to: now))
                    }
                    lastTokenInstant = now
                case .reasoning(let thought) where !thought.isEmpty:
                    if firstOutputInstant == nil {
                        firstOutputInstant = now
                        firstOutputTime = Self.seconds(from: startedAt.duration(to: now))
                    }
                    lastTokenInstant = now
                case .info(let info):
                    promptTokenCount += info.promptTokenCount
                    promptDuration += info.promptTime
                    generatedTokenCount += info.generationTokenCount
                    generateDuration += info.generateTime
                    if let rTokens = info.reasoningTokenCount {
                        reasoningTokenCount = (reasoningTokenCount ?? 0) + rTokens
                    }
                    if let telemetry = info.speculativeDecodingTelemetry {
                        acceptanceRate = telemetry.acceptanceRate
                    }
                default:
                    break
                }
            }
        }
        await benchSession.synchronize()

        let finishedAt = clock.now
        let totalDuration = Self.seconds(from: startedAt.duration(to: finishedAt))
        let wallDecodeDuration: TimeInterval? = firstOutputInstant.map {
            Self.seconds(from: $0.duration(to: lastTokenInstant ?? finishedAt))
        }
        let peakMemoryBytes = MLXDeviceGate.peakMemory
        let activeMemoryBytes = MLXDeviceGate.activeMemory
        let cacheMemoryBytes = MLXDeviceGate.cacheMemory
        let prefillTPS = promptTokenCount > 0 && promptDuration > 0
            ? Double(promptTokenCount) / promptDuration
            : nil
        let genTPS = generatedTokenCount > 0 && generateDuration > 0
            ? Double(generatedTokenCount) / generateDuration
            : nil
        let wallGenTPS: Double? = if let wallDecodeDuration, wallDecodeDuration > 0, generatedTokenCount > 0 {
            Double(generatedTokenCount) / wallDecodeDuration
        } else {
            nil
        }

        #if DEBUG
        let debugBuild = true
        #else
        let debugBuild = false
        #endif

        return ModelBenchmarkResult(
            modelName: modelName,
            timeToFirstToken: firstOutputTime ?? (promptDuration > 0 ? promptDuration : nil),
            firstVisibleTokenTime: firstVisibleTokenTime,
            prefillTokensPerSecond: prefillTPS,
            generationTokensPerSecond: genTPS,
            wallGenerationTokensPerSecond: wallGenTPS,
            promptTokenCount: promptTokenCount,
            generatedTokenCount: generatedTokenCount,
            reasoningTokenCount: reasoningTokenCount,
            modelMemoryBytes: loadedModelBytes,
            peakMemoryBytes: peakMemoryBytes > 0 ? peakMemoryBytes : nil,
            activeMemoryBytes: activeMemoryBytes > 0 ? activeMemoryBytes : nil,
            cacheMemoryBytes: cacheMemoryBytes > 0 ? cacheMemoryBytes : nil,
            speculativeAcceptanceRate: acceptanceRate,
            completedAt: .now,
            performanceProfile: sanitized.performanceProfile.resolved(),
            loadDuration: lastModelLoadDuration,
            decodeDuration: generateDuration > 0 ? generateDuration : nil,
            wallDecodeDuration: wallDecodeDuration,
            totalDuration: totalDuration,
            isWarmRun: isWarmRun,
            isDebugBuild: debugBuild,
            thermalStateLabel: Self.thermalStateLabel(ProcessInfo.processInfo.thermalState)
        )
    }

    nonisolated static func thermalStateLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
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

    private func streamAppleResponse(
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

    /// Generates a response for the localhost API, reusing the external session KV cache
    /// when the incoming transcript extends the previous turn by exact prefix.
    func streamExternalCompletion(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error> {
        let events = try await streamExternalCompletionEvents(messages: messages, settings: settings)
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let task = Task {
            do {
                for try await event in events {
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

        let (stream, continuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
        let stopSequences = parameters.stopSequences
        let maxOutputTokens = parameters.maxOutputTokens
        let task = Task {
            defer {
                if case .externalGenerating = operation {
                    operation = .idle
                }
                generationTask = nil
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

    nonisolated static func applyStopSequences(
        chunk: String,
        accumulated: inout String,
        stopSequences: [String]
    ) -> (emittedText: String, didHitStop: Bool) {
        let previousCount = accumulated.count
        accumulated.append(contentsOf: chunk)
        var earliestRange: Range<String.Index>?
        for stop in stopSequences where !stop.isEmpty {
            if let range = accumulated.range(of: stop) {
                if let current = earliestRange {
                    if range.lowerBound < current.lowerBound {
                        earliestRange = range
                    }
                } else {
                    earliestRange = range
                }
            }
        }
        if let earliestRange {
            let clipped = String(accumulated[..<earliestRange.lowerBound])
            accumulated = clipped
            let emitted = clipped.count > previousCount
                ? String(clipped.dropFirst(previousCount))
                : ""
            return (emitted, true)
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
    case finished(LocalGenerationFinishReason)
}

nonisolated enum LocalChatEngineError: LocalizedError, Sendable {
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
