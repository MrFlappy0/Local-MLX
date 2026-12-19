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
}
