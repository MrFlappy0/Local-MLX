import Foundation
import Testing
@testable import Local_MLX

@Suite("Memory gauge")
struct MemoryReadingTests {
    private let gigabyte: Int64 = 1_073_741_824

    private func snapshot(active: Int64, model: Int64?, limit: Int64? = 12) -> MLXMemorySnapshot {
        MLXMemorySnapshot(
            activeBytes: Int(active * gigabyte),
            cacheBytes: 0,
            peakBytes: Int(active * gigabyte),
            recommendedMaxBytes: limit.map { Int($0 * gigabyte) },
            modelBytes: model.map { Int($0 * gigabyte) }
        )
    }

    private func reading(
        _ snapshot: MLXMemorySnapshot?,
        isLoaded: Bool = true,
        isLoading: Bool = false,
        isApple: Bool = false
    ) -> MemoryReading {
        MemoryReading(
            snapshot: snapshot,
            physicalBytes: UInt64(16 * gigabyte),
            isModelLoaded: isLoaded,
            isLoading: isLoading,
            isAppleModel: isApple
        )
    }

    @Test("what is beyond the weights is working memory, on a scale of the whole device")
    func split() {
        let loaded = reading(snapshot(active: 6, model: 4))
        #expect(loaded.phase == .loaded)
        #expect(loaded.weightsBytes == 4 * gigabyte)
        #expect(loaded.workingBytes == 2 * gigabyte)

        let scale = MemoryScale(loaded)
        #expect(scale.weights == 0.25)
        #expect(scale.working == 0.125)
        #expect(scale.limit == 0.75)
    }

    @Test("weights never exceed what is really in memory")
    func weightsAreCapped() {
        let partial = reading(snapshot(active: 3, model: 4))
        #expect(partial.weightsBytes == 3 * gigabyte)
        #expect(partial.workingBytes == 0)
    }

    @Test("the phase follows the runtime")
    func phases() {
        #expect(reading(nil).phase == .unavailable)
        #expect(reading(snapshot(active: 0, model: nil, limit: nil), isLoaded: false).phase == .unavailable)
        #expect(reading(snapshot(active: 0, model: nil), isLoaded: false).phase == .noModel)
        #expect(reading(snapshot(active: 13, model: 12)).phase == .overLimit)
        #expect(reading(snapshot(active: 0, model: nil), isApple: true).phase == .systemManaged)
        #expect(reading(nil, isLoaded: false, isLoading: true).phase == .loading)
    }

    @Test("while loading, what arrives counts as weights")
    func loadingFillsWeights() {
        let loading = reading(snapshot(active: 2, model: nil), isLoaded: false, isLoading: true)
        #expect(loading.weightsBytes == 2 * gigabyte)
        #expect(loading.workingBytes == 0)
    }

    @Test("the gauge never overflows, and an estimate is never drawn as a measure")
    func bounds() {
        let full = MemoryScale(reading(snapshot(active: 20, model: 15)))
        #expect(full.weights + full.working == 1)
        #expect(full.isOverLimit)

        let estimate = MemoryScale(estimatedBytes: 20 * gigabyte, physicalBytes: 16 * gigabyte)
        #expect(estimate.estimate == 1)
        #expect(estimate.weights == 0)
        #expect(estimate.isOverLimit)
        #expect(estimate.limit == nil)
    }

    @Test("memory reads as the size the device is sold with")
    func nominalSize() {
        #expect(MemoryReading.nominal(Int64(7.47 * Double(gigabyte))) == 7 * gigabyte)
        #expect(MemoryReading.nominal(Int64(7.6 * Double(gigabyte))) == 8 * gigabyte)
    }
}

@Suite("Context usage")
struct ContextUsageTests {
    @Test("nothing is shown before the model reports a count")
    func needsCount() {
        #expect(ContextUsage(tokens: nil, window: 8_192, maxOutputTokens: 1_024) == nil)
        #expect(ContextUsage(tokens: 0, window: 8_192, maxOutputTokens: 1_024) == nil)
        #expect(ContextUsage(tokens: 10, window: 0, maxOutputTokens: 1_024) == nil)
    }

    @Test("nearly full is measured against the point where older messages are summarized")
    func nearlyFull() throws {
        // The reply keeps 2,000 of the 8,000 tokens, so 6,000 are left for the prompt.
        let low = try #require(ContextUsage(tokens: 5_000, window: 8_000, maxOutputTokens: 4_000))
        let high = try #require(ContextUsage(tokens: 5_400, window: 8_000, maxOutputTokens: 4_000))
        #expect(low.budget == 6_000)
        #expect(!low.isNearlyFull)
        #expect(high.isNearlyFull)
        #expect(try #require(ContextUsage(tokens: 9_000, window: 8_000, maxOutputTokens: 1)).fraction == 1)
    }
}
