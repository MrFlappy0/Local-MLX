import SwiftUI

extension View {
    /// Keeps the memory reading current while this view is on screen. Quick while the model loads or
    /// writes, slow while it waits, and a single read when no model is there to measure.
    func liveMemory(of viewModel: LocalChatViewModel) -> some View {
        modifier(LiveMemory(viewModel: viewModel))
    }
}

private struct LiveMemory: ViewModifier {
    private struct Key: Equatable {
        let isActive: Bool
        let interval: Duration?
    }

    let viewModel: LocalChatViewModel
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let key = Key(isActive: scenePhase == .active, interval: interval)
        content.task(id: key) {
            guard key.isActive else { return }
            await viewModel.refreshMemorySnapshot()
            guard let interval = key.interval else { return }
            while true {
                do { try await Task.sleep(for: interval) } catch { return }
                await viewModel.refreshMemorySnapshot()
            }
        }
    }

    private var interval: Duration? {
        if viewModel.isLoadingModel { return .milliseconds(500) }
        guard viewModel.loadedModelID != nil, !viewModel.isAppleModelLoaded else { return nil }
        return viewModel.isGenerating ? .seconds(2) : .seconds(6)
    }
}
