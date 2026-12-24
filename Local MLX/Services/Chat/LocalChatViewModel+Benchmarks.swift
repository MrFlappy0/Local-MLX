import Foundation

extension LocalChatViewModel {
    /// Persists a benchmark result. The result stays visible even if history saving fails.
    private func saveBenchmarkEntry(_ result: ModelBenchmarkResult) async {
        do {
            _ = try await benchmarkHistoryStore.append(BenchmarkHistoryEntry(result: result))
        } catch {
            errorMessage = localizedString("The benchmark result could not be saved to history.")
        }
    }

    private func cancellable<Value: Sendable>(
        _ work: @escaping @MainActor () async throws -> Value
    ) async throws -> Value {
        let task = Task { try await work() }
        cancelBenchmark = { task.cancel() }
        defer { cancelBenchmark = nil }
        return try await task.value
    }

    /// Runs a deterministic local benchmark on the loaded model without altering the active conversation.
    @discardableResult
    func runModelBenchmark(settings: GenerationSettings = .default) async -> ModelBenchmarkResult? {
        guard !isBusy
        else { return nil }

        guard let modelName = loadedModelName else {
            errorMessage = localizedString("Load a local model before running a benchmark.")
            return nil
        }

        guard operationState.begin(.benchmark) else { return nil }
        benchmarkProgressText = localizedString("Running benchmark…")
        errorMessage = nil
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        defer {
            operationState.finish(.benchmark)
            benchmarkProgressText = nil
            recordModelActivity()
        }

        do {
            let result = try await cancellable { [engine] in
                try await engine.runBenchmark(modelName: modelName, settings: settings)
            }
            lastBenchmarkResult = result
            await saveBenchmarkEntry(result)
            await refreshMemorySnapshot()
            return result
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Runs a controlled 5-profile suite (1 warm-up + 3 measured runs per profile) through the production engine.
    @discardableResult
    func runReproducibleBenchmarkSuite(
        settings: GenerationSettings = .default,
        targetTokens: Int = 512,
        profiles: [MLXPerformanceProfile] = MLXPerformanceProfile.allCases
    ) async -> [ModelBenchmarkResult] {
        guard !isBusy
        else { return [] }

        guard let modelName = loadedModelName else {
            errorMessage = localizedString("Load a local model before running a benchmark.")
            return []
        }

        guard operationState.begin(.benchmark) else { return [] }
        errorMessage = nil
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        defer {
            operationState.finish(.benchmark)
            benchmarkProgressText = nil
            recordModelActivity()
        }

        let sustainedPrompt = """
        Write a detailed 1,000-word explanation of how artificial intelligence works, covering neural networks, transformers, training, inference, memory management and GPU acceleration. Use complete paragraphs and do not summarize prematurely.
        """
        var summaryResults: [ModelBenchmarkResult] = []
        for (index, profile) in profiles.enumerated() {
            benchmarkProgressText = String(
                localized: "Benchmarking \(profile.displayTitle) (\(index + 1)/\(profiles.count))…"
            )
            var profileSettings = settings
            profileSettings.performanceProfile = profile
            do {
                let suite = try await cancellable { [engine, profileSettings] in
                    // Warm-up run excluded from measured median.
                    _ = try await engine.runBenchmark(
                        modelName: modelName,
                        settings: profileSettings,
                        targetTokens: min(targetTokens, 64),
                        isWarmRun: false,
                        prompt: sustainedPrompt
                    )
                    return try await engine.runBenchmarkSuite(
                        modelName: modelName,
                        settings: profileSettings,
                        runs: 3,
                        targetTokens: targetTokens,
                        prompt: sustainedPrompt
                    )
                }
                if let medianTPS = suite.medianGenerationTPS,
                   let representative = suite.runs.min(by: {
                       abs(($0.generationTokensPerSecond ?? 0) - medianTPS)
                           < abs(($1.generationTokensPerSecond ?? 0) - medianTPS)
                   }) ?? suite.runs.last {
                    summaryResults.append(representative)
                    lastBenchmarkResult = representative
                    await saveBenchmarkEntry(representative)
                }
            } catch {
                errorMessage = error.localizedDescription
                break
            }
        }
        await refreshMemorySnapshot()
        return summaryResults
    }
}
