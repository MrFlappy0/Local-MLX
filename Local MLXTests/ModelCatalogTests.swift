import Foundation
import Testing
@testable import Local_MLX

@MainActor
struct ModelCatalogTests {
    private func entry(_ id: String, downloads: Int, bytes: Int64?) -> ModelCatalogEntry {
        ModelCatalogEntry(
            id: id, kind: .text, author: nil, revision: "main", downloadFiles: [],
            estimatedSizeBytes: bytes, estimatedWeightBytes: bytes,
            maximumContextTokens: nil, estimatedKVCacheBytesPerToken: nil,
            downloads: downloads, likes: nil
        )
    }

    @Test func smallestSortPutsUnknownSizesLast() {
        var filters = ModelCatalogFilters()
        filters.sort = .smallest
        let result = filters.apply(
            to: [entry("a/unknown", downloads: 9, bytes: nil), entry("a/big", downloads: 5, bytes: 9_000), entry("a/small", downloads: 1, bytes: 100)],
            physicalMemoryBytes: 16_000_000_000
        )
        #expect(result.map(\.id) == ["a/small", "a/big", "a/unknown"])
    }

    @Test func maximumSizeExcludesLargeAndUnknownModels() {
        var filters = ModelCatalogFilters()
        filters.maxSizeGB = 4
        let result = filters.apply(
            to: [entry("a/unknown", downloads: 1, bytes: nil), entry("a/large", downloads: 1, bytes: 8_000_000_000), entry("a/ok", downloads: 1, bytes: 1_000_000_000)],
            physicalMemoryBytes: 64_000_000_000
        )
        #expect(result.map(\.id) == ["a/ok"])
    }

    @Test func readmeCleaningRemovesFrontMatterImagesAndHTML() {
        let cleaned = ModelReadmeLoader.clean("---\nlicense: mit\n---\n# Title\n![logo](https://example.com/a.png)\n<p align=\"center\">Hello</p>")
        #expect(cleaned == "# Title\n\nHello")
    }

    @Test func familyIsMatchedFromRepositoryName() {
        #expect(ModelFamily.matching(repositoryID: "mlx-community/Qwen3-4B-4bit")?.name == "Qwen")
        #expect(ModelFamily.matching(repositoryID: "qwen-fan/unrelated-model") == nil)
        #expect(ModelFamily.matching(repositoryID: "a/DeepSeek-R1-Qwen3-8B")?.name == "DeepSeek")
    }

    @Test func conversationDatesFallIntoSidebarBuckets() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_000_000 * 86_400 / 50 + 43_200)
        func group(daysAgo: Double) -> ConversationDateGroup {
            ConversationDateGroup(date: now.addingTimeInterval(-daysAgo * 86_400), now: now, calendar: calendar)
        }
        #expect(group(daysAgo: 0) == .today)
        #expect(group(daysAgo: 1) == .yesterday)
        #expect(group(daysAgo: 4) == .previousWeek)
        #expect(group(daysAgo: 30) == .older)
    }
}
