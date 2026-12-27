import CoreImage
import Foundation
import FoundationModels
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers

/// Timing a model on a fixed prompt.
extension LocalChatEngine {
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
            scheduleIdleCacheTrim()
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
            scheduleIdleCacheTrim()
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
}
