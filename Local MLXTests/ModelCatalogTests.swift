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

struct DeviceModelRecommendationsTests {
    @Test("suggests smaller builds on iPhone than on a large Mac")
    func differsByPlatform() {
        let phone = DeviceModelRecommendations.models(physicalMemoryBytes: 8 << 30, platform: .iOS)
        let mac = DeviceModelRecommendations.models(physicalMemoryBytes: 64 << 30, platform: .macOS)
        #expect(phone.map(\.approximateGigabytes).max()! < 3)
        #expect(Set(phone.map(\.id)).isDisjoint(with: mac.map(\.id)))
        #expect(Set(phone.map(\.useCase)) == Set(ModelSetupUseCase.allCases))
    }

    @Test("every Mac size gets one pick per use that fits, and larger Macs get larger builds",
          arguments: [8, 16, 24, 32, 48, 64, 96, 128, 512])
    func fitsMemory(gigabytes: Int) {
        let picks = DeviceModelRecommendations.models(physicalMemoryBytes: UInt64(gigabytes) << 30, platform: .macOS)
        #expect(picks.map(\.useCase) == [.quickChat, .documents, .coding, .vision])
        for pick in picks {
            let minimum = ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(
                weightBytes: Int64(pick.approximateGigabytes * 1_000_000_000),
                kvCacheBytesPerToken: 100_000
            )
            #expect(minimum.map { $0 <= gigabytes } == true, "\(pick.id)")
        }
        #expect(picks.contains { $0.approximateGigabytes > 40 } == (gigabytes >= 96))
        #expect(Set(picks.map(\.id)).count == picks.count)
        if gigabytes == 16 { #expect(picks[1].approximateGigabytes > 4) }
    }
}

struct MixtureOfExpertsTests {
    @Test("reads the expert counts under the names different architectures use")
    func parses() throws {
        let qwen = try #require(MixtureOfExperts(configuration: ["num_experts": 128, "num_experts_per_tok": 8]))
        #expect(qwen.experts == 128 && qwen.activePerToken == 8)
        let glm = try #require(MixtureOfExperts(configuration: ["n_routed_experts": 64]))
        #expect(glm.experts == 64 && glm.activePerToken == nil)
        #expect(MixtureOfExperts(configuration: ["num_experts": 0]) == nil)
        #expect(MixtureOfExperts(configuration: ["hidden_size": 4096]) == nil)
    }

    @Test("names the smallest Mac that holds a large model")
    func minimumMac() {
        #expect(ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(weightBytes: 4_600_000_000) == 16)
        #expect(ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(weightBytes: 59_000_000_000, kvCacheBytesPerToken: 100_000) == 128)
        #expect(ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(weightBytes: nil) == nil)
        #expect(ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(weightBytes: 900_000_000_000) == nil)
    }
}

struct ModelLoadingGuardrailTests {
    @Test("tightens the size limit from relaxed to strict and enforces nothing when off")
    func limits() {
        let memory: UInt64 = 16 << 30
        let limit = { (guardrail: ModelLoadingGuardrail) in
            guardrail.maximumWeightBytes(physicalMemoryBytes: memory, platform: .macOS, customGigabytes: 3)
        }
        #expect(limit(.off) == nil)
        #expect(limit(.relaxed)! > limit(.balanced)!)
        #expect(limit(.balanced)! > limit(.strict)!)
        #expect(limit(.custom) == 3 << 30)
    }
}
