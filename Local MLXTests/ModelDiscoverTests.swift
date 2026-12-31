import Testing
@testable import Local_MLX

@MainActor
struct ModelDiscoverTests {
    @Test func quickFilterTogglesBackToEveryModel() {
        var filters = ModelCatalogFilters()
        filters.toggle(.coding)
        #expect(filters.section == .coding)
        filters.toggle(.reasoning)
        #expect(filters.section == .reasoning)
        filters.toggle(.reasoning)
        #expect(filters.section == .all)
    }

    @Test func overviewShowsOnlyWhileNothingNarrowsTheCatalog() {
        let filters = ModelCatalogFilters()
        #expect(filters.showsOverview(searchText: "", organization: "", kind: .text))
        #expect(!filters.showsOverview(searchText: "qwen", organization: "", kind: .text))
        #expect(!filters.showsOverview(searchText: "", organization: "Qwen", kind: .text))
        #expect(!filters.showsOverview(searchText: "", organization: "", kind: .vision))
        #expect(!ModelCatalogFilters(onlyFitsMemory: true).showsOverview(searchText: "", organization: "", kind: .text))
    }

    @Test func detailOffersTheOneActionThatFitsTheState() {
        func action(installed: Bool = false, downloading: Bool = false, finalizing: Bool = false, retry: Bool = false, partial: Int64 = 0) -> ModelPrimaryAction {
            .resolve(isInstalled: installed, isDownloading: downloading, isFinalizing: finalizing, canRetry: retry, cachedPartialBytes: partial)
        }
        #expect(action() == .download)
        #expect(action(partial: 10) == .resume(bytes: 10))
        #expect(action(retry: true, partial: 10) == .retry)
        #expect(action(downloading: true, retry: true) == .cancel)
        #expect(action(downloading: true, finalizing: true) == .installing)
        #expect(action(installed: true, downloading: true) == .use)
    }
}
