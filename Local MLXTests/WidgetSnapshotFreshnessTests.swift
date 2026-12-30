import Foundation
import Testing
@testable import Local_MLX

@Suite("Widget snapshot freshness and memory")
struct WidgetSnapshotFreshnessTests {
    private let published = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let gigabyte: Int64 = 1_073_741_824

    private func snapshot(
        status: String = "Ready",
        memory: LocalMLXWidgetMemory? = nil,
        updatedAt: Date
    ) -> LocalMLXWidgetSnapshot {
        LocalMLXWidgetSnapshot(
            activeModelName: "Model",
            modelStatus: status,
            isGenerating: false,
            lastTokensPerSecond: nil,
            loadedModelMemoryBytes: nil,
            recentConversations: [],
            memory: memory,
            updatedAt: updatedAt
        )
    }

    @Test("measures become old at the stale date, not before")
    func staleness() {
        let current = snapshot(updatedAt: published)
        let limit = published.addingTimeInterval(LocalMLXWidgetSnapshot.staleInterval)
        #expect(!current.isStale(at: limit.addingTimeInterval(-1)))
        #expect(current.isStale(at: limit))
    }

    @Test("the timeline adds the stale date only while it is still ahead")
    func timeline() {
        let current = snapshot(updatedAt: published)
        #expect(LocalMLXWidgetSnapshot.timelineDates(for: current, from: published) == [published, current.staleDate])
        let later = current.staleDate.addingTimeInterval(60)
        #expect(LocalMLXWidgetSnapshot.timelineDates(for: current, from: later) == [later])
        #expect(LocalMLXWidgetSnapshot.timelineDates(for: nil, from: published) == [published])
    }

    @Test("an unchanged snapshot is written again only after the refresh interval")
    func rewriting() {
        let stored = snapshot(updatedAt: published)
        let soon = published.addingTimeInterval(LocalMLXWidgetSnapshot.refreshInterval - 1)
        let due = published.addingTimeInterval(LocalMLXWidgetSnapshot.refreshInterval)
        #expect(!snapshot(updatedAt: soon).supersedes(stored))
        #expect(snapshot(updatedAt: due).supersedes(stored))
        #expect(snapshot(status: "Loading", updatedAt: soon).supersedes(stored))
    }

    @Test("only a measured reading gives the widget a gauge")
    func measuredMemoryOnly() {
        let measured = MLXMemorySnapshot(
            activeBytes: Int(5 * gigabyte),
            cacheBytes: 0,
            peakBytes: Int(5 * gigabyte),
            recommendedMaxBytes: Int(4 * gigabyte),
            modelBytes: Int(4 * gigabyte)
        )
        func reading(
            _ snapshot: MLXMemorySnapshot?, isLoading: Bool = false, isApple: Bool = false
        ) -> MemoryReading {
            MemoryReading(
                snapshot: snapshot,
                physicalBytes: UInt64(8 * gigabyte),
                isModelLoaded: true,
                isLoading: isLoading,
                isAppleModel: isApple
            )
        }
        #expect(LocalMLXWidgetMemory(reading(nil)) == nil)
        #expect(LocalMLXWidgetMemory(reading(measured, isApple: true)) == nil)
        #expect(LocalMLXWidgetMemory(reading(measured, isLoading: true)) == nil)
        #expect(LocalMLXWidgetMemory(reading(measured))?.isOverLimit == true)
        #expect(LocalMLXWidgetMemory(reading(measured))?.usedBytes == 5 * gigabyte)
    }

    @Test("the widget's bar is a share of the device memory")
    func widgetScale() {
        let memory = LocalMLXWidgetMemory(
            weightsBytes: 4 * gigabyte,
            workingBytes: 2 * gigabyte,
            limitBytes: 6 * gigabyte,
            isOverLimit: false
        )
        let scale = memory.scale(physicalBytes: 8 * gigabyte)
        #expect(scale.weights == 0.5)
        #expect(scale.working == 0.25)
        #expect(scale.limit == 0.75)
    }

    @Test("memory survives being written and read")
    func memoryRoundTrip() throws {
        let memory = LocalMLXWidgetMemory(
            weightsBytes: gigabyte,
            workingBytes: 0,
            limitBytes: nil,
            isOverLimit: false
        )
        let data = try JSONEncoder().encode(snapshot(memory: memory, updatedAt: published))
        let read = try JSONDecoder().decode(LocalMLXWidgetSnapshot.self, from: data)
        #expect(read.memory == memory)
    }
}
