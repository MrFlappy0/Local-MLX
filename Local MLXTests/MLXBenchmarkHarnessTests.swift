import Foundation
import HuggingFace
import Testing
@testable import Local_MLX

@Suite("Reproducible MLX benchmark harness")
struct MLXBenchmarkHarnessTests {
    private static let sustainedPrompt =
        "Write a detailed 1,000-word explanation of how artificial intelligence works, covering neural networks, " +
        "transformers, training, inference, memory management and GPU acceleration. Use complete paragraphs and " +
        "do not summarize prematurely."

    private struct DiscrepancyConfig {
        let label: String
        let prompt: String?
        let targetTokens: Int
        let thinking: Bool
        let profile: MLXPerformanceProfile
    }

    private struct ScenarioReport: Codable {
        let modelName: String
        let scenario: String
        let profile: String
        let buildConfiguration: String
        let thinkingEnabled: Bool
        let targetTokens: Int
        let loadDurationSeconds: Double?
        let promptTokens: Int
        let medianGeneratedTokens: Double
        let medianReasoningTokens: Double?
        let medianDecodeTPS: Double
        let minDecodeTPS: Double
        let maxDecodeTPS: Double
        let medianWallDecodeTPS: Double?
        let medianPrefillTPS: Double?
        let medianTTFTSeconds: Double?
        let medianFirstVisibleSeconds: Double?
        let peakMetalMemoryMB: Double?
        let activeMetalMemoryMB: Double?
        let cacheMetalMemoryMB: Double?
        let modelWeightMB: Double?
        let thermalState: String
    }

    private struct BenchmarkRunReport: Codable {
        let timestampISO8601: String
        let chipName: String
        let physicalMemoryGB: Double
        let osVersion: String
        let buildConfiguration: String
        let scenarios: [ScenarioReport]
    }

    @Test("runs controlled MLX benchmarks when LOCAL_MLX_RUN_BENCHMARKS=1")
    func runControlledBenchmarksIfEnabled() async throws {
        guard ProcessInfo.processInfo.environment["LOCAL_MLX_RUN_BENCHMARKS"] == "1" else {
            return
        }

        let targetFilter = ProcessInfo.processInfo.environment["LOCAL_MLX_BENCHMARK_FILTER"]?.lowercased()
        let discovered = await discoverInstalledModels()
        #expect(!discovered.isEmpty, "Expected at least one installed local MLX model in library or Hugging Face cache.")

        var reports: [ScenarioReport] = []

        #if DEBUG
        let buildConfig = "Debug (-Onone)"
        #else
        let buildConfig = "Release (-O)"
        #endif

        // 1. Discrepancy matrix on Qwen3-0.6B-4bit (short vs sustained, thinking on vs off)
        if let qwen06B = discovered.first(where: { $0.name.lowercased().contains("qwen3-0.6b") }),
           targetFilter == nil || targetFilter == "all" || targetFilter == "discrepancy" {
            let discrepancyConfigs: [DiscrepancyConfig] = [
                .init(label: "short-64-thinking-off", prompt: nil, targetTokens: 64, thinking: false, profile: .balanced),
                .init(label: "short-64-thinking-on", prompt: nil, targetTokens: 64, thinking: true, profile: .balanced),
                .init(
                    label: "sustained-1024-thinking-on",
                    prompt: Self.sustainedPrompt,
                    targetTokens: 1024,
                    thinking: true,
                    profile: .balanced
                ),
                .init(
                    label: "sustained-1024-thinking-off",
                    prompt: Self.sustainedPrompt,
                    targetTokens: 1024,
                    thinking: false,
                    profile: .balanced
                )
            ]

            for config in discrepancyConfigs {
                let scenario = try await measureScenario(
                    modelName: qwen06B.name,
                    modelURL: qwen06B.url,
                    scenario: config.label,
                    profile: config.profile,
                    thinking: config.thinking,
                    targetTokens: config.targetTokens,
                    prompt: config.prompt,
                    buildConfig: buildConfig
                )
                reports.append(scenario)
            }
        }

        // 2. Five-profile matrix on Qwen3-0.6B-4bit and Qwen3-8B-4bit (sustained 512 tokens, Release-focused)
        let profileModels = discovered.filter {
            let lower = $0.name.lowercased()
            return lower.contains("qwen3-0.6b") || lower.contains("qwen3-8b")
        }
        if targetFilter == nil || targetFilter == "all" || targetFilter == "profiles" {
            let profileTokens = Int(ProcessInfo.processInfo.environment["LOCAL_MLX_BENCHMARK_TOKENS"] ?? "") ?? 512
            let profiles: [MLXPerformanceProfile] = [.automatic, .balanced, .maxPerformance, .energyEfficient, .lowMemory]
            for model in profileModels {
                for profile in profiles {
                    let scenario = try await measureScenario(
                        modelName: model.name,
                        modelURL: model.url,
                        scenario: "profile-\(profile.rawValue)-\(profileTokens)",
                        profile: profile,
                        thinking: false,
                        targetTokens: profileTokens,
                        prompt: Self.sustainedPrompt,
                        buildConfig: buildConfig
                    )
                    reports.append(scenario)
                }
            }
        }

        let report = BenchmarkRunReport(
            timestampISO8601: ISO8601DateFormatter().string(from: .now),
            chipName: AppleSiliconHardwareProfile.current.chipName,
            physicalMemoryGB: Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            buildConfiguration: buildConfig,
            scenarios: reports
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(report)
        let tag = buildConfig.lowercased().contains("debug") ? "debug" : "release"
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-mlx-benchmark-\(tag).json")
        try json.write(to: outputURL, options: [.atomic])
        print("BENCHMARK_REPORT_PATH=\(outputURL.path)")
        if let jsonString = String(bytes: json, encoding: .utf8) {
            print(jsonString)
        }
    }

    private func measureScenario(
        modelName: String,
        modelURL: URL,
        scenario: String,
        profile: MLXPerformanceProfile,
        thinking: Bool,
        targetTokens: Int,
        prompt: String?,
        buildConfig: String
    ) async throws -> ScenarioReport {
        let engine = LocalChatEngine()
        var settings = GenerationSettings.default
        settings.performanceProfile = profile
        settings.enableThinking = thinking
        settings.temperature = 0
        settings.seed = 42
        settings.maxOutputTokens = targetTokens

        try await engine.load(
            from: modelURL,
            kind: .text,
            performanceProfile: profile,
            initialSettings: settings
        )
        let loadDuration = await engine.loadDuration()

        // Explicit warm-up pass excluded from measured statistics
        _ = try await engine.runBenchmark(
            modelName: modelName,
            settings: settings,
            targetTokens: min(targetTokens, 64),
            isWarmRun: false,
            prompt: prompt
        )

        var runs: [ModelBenchmarkResult] = []
        runs.reserveCapacity(3)
        for _ in 0..<3 {
            let result = try await engine.runBenchmark(
                modelName: modelName,
                settings: settings,
                targetTokens: targetTokens,
                isWarmRun: true,
                prompt: prompt
            )
            runs.append(result)
        }

        _ = await engine.unload()

        let decodeTPS = runs.compactMap(\.generationTokensPerSecond)
        let wallTPS = runs.compactMap(\.wallGenerationTokensPerSecond)
        let prefillTPS = runs.compactMap(\.prefillTokensPerSecond)
        let ttfts = runs.compactMap(\.timeToFirstToken)
        let firstVisibles = runs.compactMap(\.firstVisibleTokenTime)
        let peaksMB = runs.compactMap(\.peakMemoryBytes).map { Double($0) / 1_048_576.0 }
        let activeMB = runs.compactMap(\.activeMemoryBytes).map { Double($0) / 1_048_576.0 }
        let cacheMB = runs.compactMap(\.cacheMemoryBytes).map { Double($0) / 1_048_576.0 }
        let genCounts = runs.map { Double($0.generatedTokenCount) }
        let reasonCounts = runs.compactMap(\.reasoningTokenCount).map(Double.init)

        return ScenarioReport(
            modelName: modelName,
            scenario: scenario,
            profile: profile.rawValue,
            buildConfiguration: buildConfig,
            thinkingEnabled: thinking,
            targetTokens: targetTokens,
            loadDurationSeconds: loadDuration,
            promptTokens: runs.first?.promptTokenCount ?? 0,
            medianGeneratedTokens: median(genCounts) ?? 0,
            medianReasoningTokens: median(reasonCounts),
            medianDecodeTPS: median(decodeTPS) ?? 0,
            minDecodeTPS: decodeTPS.min() ?? 0,
            maxDecodeTPS: decodeTPS.max() ?? 0,
            medianWallDecodeTPS: median(wallTPS),
            medianPrefillTPS: median(prefillTPS),
            medianTTFTSeconds: median(ttfts),
            medianFirstVisibleSeconds: median(firstVisibles),
            peakMetalMemoryMB: peaksMB.max(),
            activeMetalMemoryMB: median(activeMB),
            cacheMetalMemoryMB: median(cacheMB),
            modelWeightMB: runs.first?.modelMemoryBytes.map { Double($0) / 1_048_576.0 },
            thermalState: runs.last?.thermalStateLabel ?? "Unknown"
        )
    }

    private func discoverInstalledModels() async -> [(name: String, url: URL)] {
        var found: [(name: String, url: URL)] = []
        let repo = ModelLibraryRepository()
        if let snapshot = try? await repo.load() {
            for model in snapshot.models {
                if let url = try? await repo.directoryURL(for: model) {
                    found.append((model.name, url))
                }
            }
        }

        if let explicitDir = ProcessInfo.processInfo.environment["LOCAL_MLX_BENCHMARK_MODEL_DIR"],
           !explicitDir.isEmpty {
            let url = URL(fileURLWithPath: explicitDir, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("config.json").path) {
                found.append((url.lastPathComponent, url))
            }
        }

        // Also scan standard Hugging Face hub cache snapshots if needed.
        let candidateHubRoots = [
            HubCache.default.cacheDirectory.appendingPathComponent("models", isDirectory: true),
            FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent("huggingface/hub", isDirectory: true),
        ].compactMap { $0 }

        for cacheRoot in candidateHubRoots {
            guard let repoDirs = try? FileManager.default.contentsOfDirectory(at: cacheRoot, includingPropertiesForKeys: nil) else {
                continue
            }
            for repoDir in repoDirs where repoDir.lastPathComponent.hasPrefix("models--") {
                let repoName = repoDir.lastPathComponent
                    .replacingOccurrences(of: "models--", with: "")
                    .replacingOccurrences(of: "--", with: "/")
                guard !found.contains(where: { $0.name.caseInsensitiveCompare(repoName) == .orderedSame }) else {
                    continue
                }
                let snapshotsDir = repoDir.appendingPathComponent("snapshots", isDirectory: true)
                if let revisions = try? FileManager.default.contentsOfDirectory(at: snapshotsDir, includingPropertiesForKeys: nil),
                   let snapshot = revisions.first(where: {
                       FileManager.default.fileExists(atPath: $0.appendingPathComponent("config.json").path)
                   }) {
                    found.append((repoName, snapshot))
                }
            }
        }

        return found
    }

    private func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2.0
        }
        return sorted[mid]
    }
}
