import Testing
@testable import Local_MLX

@Suite("Local model state")
@MainActor
struct LocalModelStateTests {
    @Test("the empty state has its own title")
    func noneTitleDiffersFromReady() {
        #expect(LocalModelState.none.title.key != LocalModelState.ready(name: "x").title.key)
    }

    @Test("loading and failed states have distinct titles")
    func loadingAndFailedDiffer() {
        #expect(LocalModelState.loading(name: "x").title.key != LocalModelState.failed(name: "x").title.key)
        #expect(LocalModelState.loading(name: "x").title.key != LocalModelState.ready(name: "x").title.key)
    }

    @Test("no selected model resolves to none")
    func noSelectionIsNone() {
        let state = LocalModelState.resolve(selectedName: nil, isLoaded: true, isLoading: false, hasLoadError: false)
        #expect(state == .none)
    }

    @Test("a model being loaded resolves to loading, even with a stale error")
    func loadingWins() {
        let state = LocalModelState.resolve(selectedName: "Qwen", isLoaded: false, isLoading: true, hasLoadError: true)
        #expect(state == .loading(name: "Qwen"))
    }

    @Test("a load error resolves to failed")
    func errorResolvesToFailed() {
        let state = LocalModelState.resolve(selectedName: "Qwen", isLoaded: false, isLoading: false, hasLoadError: true)
        #expect(state == .failed(name: "Qwen"))
    }

    @Test("a loaded model resolves to ready")
    func loadedResolvesToReady() {
        let state = LocalModelState.resolve(selectedName: "Qwen", isLoaded: true, isLoading: false, hasLoadError: false)
        #expect(state == .ready(name: "Qwen"))
    }

    @Test("a selected but unloaded model resolves to none")
    func selectedButUnloadedIsNone() {
        let state = LocalModelState.resolve(selectedName: "Qwen", isLoaded: false, isLoading: false, hasLoadError: false)
        #expect(state == .none)
    }
}
