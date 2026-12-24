import Foundation
import Testing
@testable import Local_MLX

@Suite("Generation settings and metrics")
struct GenerationSettingsTests {
    @Test("keeps sampling and MLX performance values inside safe ranges")
    func settingsAreSanitized() {
        #expect(GenerationSettings().performanceProfile == .automatic)

        let settings = GenerationSettings(
            temperature: 8,
            topP: -1,
            maxOutputTokens: Int.max,
            performanceProfile: .maxPerformance,
            kvCacheBits: 16,
            maxKVSize: 999_999,
            prefillStepSize: 16
        )

        #expect(settings.temperature == GenerationSettings.temperatureRange.upperBound)
        #expect(settings.topP == GenerationSettings.topPRange.lowerBound)
        #expect(settings.maxOutputTokens == GenerationSettings.maxOutputTokensRange.upperBound)
        #expect(settings.performanceProfile == .maxPerformance)
        #expect(settings.kvCacheBits == nil)
        #expect(settings.maxKVSize == GenerationSettings.maxKVSizeRange.upperBound)
        #expect(settings.prefillStepSize == GenerationSettings.prefillStepSizeRange.lowerBound)

        let nonFinite = GenerationSettings(
            temperature: .nan,
            topP: .infinity,
            maxOutputTokens: 0,
            kvCacheBits: 4
        )
        #expect(nonFinite.temperature == GenerationSettings.defaultTemperature)
        #expect(nonFinite.topP == GenerationSettings.defaultTopP)
        #expect(nonFinite.maxOutputTokens == GenerationSettings.maxOutputTokensRange.lowerBound)
        #expect(nonFinite.kvCacheBits == 4)
    }

    @Test("decodes legacy settings JSON without MLX performance fields")
    func decodesLegacySettings() throws {
        let legacyJSON = Data(
            #"{"temperature":0.5,"topP":0.8,"maxOutputTokens":512}"#.utf8
        )
        let decoded = try JSONDecoder().decode(GenerationSettings.self, from: legacyJSON)
        #expect(decoded.temperature == 0.5)
        #expect(decoded.topP == 0.8)
        #expect(decoded.maxOutputTokens == 512)
        #expect(decoded.performanceProfile == .platformDefault)
        #expect(decoded.kvCacheBits == nil)
        #expect(decoded.maxKVSize == nil)
        #expect(decoded.prefillStepSize == nil)
        #expect(decoded.enableThinking == true)
    }

    @MainActor
    @Test("persists settings and reloads them")
    func settingsPersistAcrossStoreInstances() {
        let suiteName = "GenerationSettingsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let key = "settings"
        let first = GenerationSettingsStore(defaults: defaults, key: key)
        first.setTemperature(1.2)
        first.setTopP(0.65)
        first.setMaxOutputTokens(2_048)
        first.setPerformanceProfile(.maxPerformance)
        first.setKVCacheBits(8)
        first.setMaxKVSize(16_384)
        first.setPrefillStepSize(1_024)

        let reloaded = GenerationSettingsStore(defaults: defaults, key: key)
        #expect(reloaded.settings == first.settings)
        #expect(reloaded.settings.temperature == 1.2)
        #expect(reloaded.settings.topP == 0.65)
        #expect(reloaded.settings.maxOutputTokens == 2_048)
        #expect(reloaded.settings.performanceProfile == .maxPerformance)
        #expect(reloaded.settings.kvCacheBits == 8)
        #expect(reloaded.settings.maxKVSize == 16_384)
        #expect(reloaded.settings.prefillStepSize == 1_024)
    }

    @Test("a reply cut at the output limit stays marked after saving")
    func outputLimitIsFlaggedAndPersisted() async throws {
        let stream = AsyncThrowingStream<LocalChatEngineUpdate, Error> { continuation in
            continuation.yield(.finished(.length))
            continuation.finish()
        }
        var flagged = false
        try await ChatStreamCoalescer.consume(stream: stream) { batch in
            flagged = batch.hitOutputLimit
        }
        #expect(flagged)

        var metrics = GenerationMetrics(
            timeToFirstToken: nil,
            generatedTokenCount: 8,
            generationDuration: 1,
            tokenCountSource: .model
        )
        metrics.hitOutputLimit = true
        let restored = try JSONDecoder().decode(GenerationMetrics.self, from: JSONEncoder().encode(metrics))
        #expect(restored.hitOutputLimit == true)
    }

    @Test("uses exact model counts and rejects invalid performance values")
    func metricsKeepCountsAndSanitizeRates() {
        let exact = GenerationMetrics(
            timeToFirstToken: 0.42,
            generatedTokenCount: 48,
            generationDuration: 2,
            tokenCountSource: .model,
            promptTokenCount: 120,
            cachedPromptTokenCount: 80,
            promptDuration: 0.5,
            peakMemoryBytes: 512_000_000,
            reasoningTokenCount: 14,
            speculativeAcceptanceRate: 0.72
        )
        #expect(exact.timeToFirstToken == 0.42)
        #expect(exact.generatedTokenCount == 48)
        #expect(exact.tokensPerSecond == 24)
        #expect(exact.promptTokenCount == 120)
        #expect(exact.cachedPromptTokenCount == 80)
        #expect(exact.promptTokensPerSecond == 240)
        #expect(exact.peakMemoryBytes == 512_000_000)
        #expect(exact.reasoningTokenCount == 14)
        #expect(exact.speculativeAcceptanceRate == 0.72)
        #expect(!exact.usesEstimatedTokenCount)

        let invalid = GenerationMetrics(
            timeToFirstToken: .infinity,
            generatedTokenCount: -1,
            generationDuration: 0,
            tokenCountSource: .model,
            promptTokenCount: -5,
            promptDuration: 0,
            peakMemoryBytes: -10,
            speculativeAcceptanceRate: 1.5
        )
        #expect(invalid.timeToFirstToken == nil)
        #expect(invalid.generatedTokenCount == 0)
        #expect(invalid.tokensPerSecond == nil)
        #expect(invalid.promptTokenCount == 0)
        #expect(invalid.promptTokensPerSecond == nil)
        #expect(invalid.peakMemoryBytes == nil)
        #expect(invalid.speculativeAcceptanceRate == nil)
    }

    @Test("sanitizes invalid metrics restored from local history")
    func decodedMetricsAreSanitized() throws {
        let data = Data(
            #"{"timeToFirstToken":-3,"generatedTokenCount":-8,"tokensPerSecond":-12,"tokenCountSource":"model"}"#.utf8
        )

        let restored = try JSONDecoder().decode(GenerationMetrics.self, from: data)

        #expect(restored.timeToFirstToken == nil)
        #expect(restored.generatedTokenCount == 0)
        #expect(restored.tokensPerSecond == nil)
        #expect(restored.tokenCountSource == .model)
    }
}
