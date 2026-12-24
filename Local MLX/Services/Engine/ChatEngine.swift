import Foundation

/// What the app needs from a model runtime. `LocalChatEngine` is the real one; tests use a
/// scripted one, so turns, edits and tool calls can be checked without loading weights.
nonisolated protocol ChatEngine: Actor {
    func load(
        from directoryURL: URL,
        kind: LocalModelKind,
        performanceProfile: MLXPerformanceProfile,
        draftModelURL: URL?,
        draftModelEstimatedBytes: Int,
        initialSettings: GenerationSettings?
    ) async throws
    func loadAppleModel() throws
    func warmUpLoadedModel(performanceProfile: MLXPerformanceProfile, settings: GenerationSettings?) async
    func unload() -> Bool
    func reset() async throws
    func restore(history: [ChatMessage], instructions: String?) async throws
    func setInstructions(_ instructions: String?) throws

    func streamResponse(
        to prompt: String,
        settings: GenerationSettings,
        images: [Data]
    ) throws -> AsyncThrowingStream<LocalChatEngineUpdate, Error>
    func stopGeneration() async

    func streamExternalCompletionEvents(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<LocalExternalCompletionEvent, Error>
    func stopExternalGeneration() async

    func contextTokenCount() -> Int?
    func loadDuration() -> TimeInterval?
    func memorySnapshot() -> MLXMemorySnapshot
    func trimCacheForBackground()
    func handleMemoryPressure(unloadIfIdle: Bool) -> Bool

    func runBenchmark(
        modelName: String,
        settings: GenerationSettings,
        targetTokens: Int,
        isWarmRun: Bool,
        prompt: String?,
        instructions: String?
    ) async throws -> ModelBenchmarkResult
    func runBenchmarkSuite(
        modelName: String,
        settings: GenerationSettings,
        runs: Int,
        targetTokens: Int,
        prompt: String?,
        instructions: String?
    ) async throws -> BenchmarkSuiteSummary
}

/// The defaults callers rely on: a protocol requirement cannot declare them itself.
extension ChatEngine {
    func load(
        from directoryURL: URL,
        kind: LocalModelKind,
        performanceProfile: MLXPerformanceProfile,
        initialSettings: GenerationSettings?
    ) async throws {
        try await load(
            from: directoryURL,
            kind: kind,
            performanceProfile: performanceProfile,
            draftModelURL: nil,
            draftModelEstimatedBytes: 0,
            initialSettings: initialSettings
        )
    }

    func streamResponse(
        to prompt: String,
        settings: GenerationSettings
    ) throws -> AsyncThrowingStream<LocalChatEngineUpdate, Error> {
        try streamResponse(to: prompt, settings: settings, images: [])
    }

    func runBenchmark(modelName: String, settings: GenerationSettings) async throws -> ModelBenchmarkResult {
        try await runBenchmark(
            modelName: modelName,
            settings: settings,
            targetTokens: 96,
            isWarmRun: true,
            prompt: nil,
            instructions: nil
        )
    }

    func runBenchmark(
        modelName: String,
        settings: GenerationSettings,
        targetTokens: Int,
        isWarmRun: Bool,
        prompt: String?
    ) async throws -> ModelBenchmarkResult {
        try await runBenchmark(
            modelName: modelName,
            settings: settings,
            targetTokens: targetTokens,
            isWarmRun: isWarmRun,
            prompt: prompt,
            instructions: nil
        )
    }

    func runBenchmarkSuite(
        modelName: String,
        settings: GenerationSettings,
        runs: Int,
        targetTokens: Int,
        prompt: String?
    ) async throws -> BenchmarkSuiteSummary {
        try await runBenchmarkSuite(
            modelName: modelName,
            settings: settings,
            runs: runs,
            targetTokens: targetTokens,
            prompt: prompt,
            instructions: nil
        )
    }
}

extension LocalChatEngine: ChatEngine {}
