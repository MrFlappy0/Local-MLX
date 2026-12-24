import Foundation
import Testing
@testable import Local_MLX

@Suite("Model download lifetime")
@MainActor
struct ModelDownloadLifetimeTests {
    private func makeEntry(_ name: String) -> ModelCatalogEntry {
        ModelCatalogEntry(
            id: "local-mlx-tests/\(name)",
            kind: .text,
            author: "local-mlx-tests",
            revision: "main",
            downloadFiles: ["config.json"],
            estimatedSizeBytes: 1,
            estimatedWeightBytes: 1,
            parameterCount: 1,
            license: "apache-2.0",
            maximumContextTokens: 1,
            estimatedKVCacheBytesPerToken: nil,
            downloads: 0,
            likes: 0
        )
    }

    @Test("the coordinator keeps one download, rejects a duplicate, and can still cancel it")
    func downloadOutlivesItsScreen() async throws {
        let library = LocalModelLibrary(previewModels: [])
        let coordinator = AppCoordinator(modelLibrary: library, dependencies: .scratch)
        let first = makeEntry("first")

        coordinator.modelCenter.download(first, into: library)
        // A screen reopened during the download reads the same state.
        coordinator.modelCenter.download(makeEntry("second"), into: library)
        #expect(coordinator.modelCenter.downloadingModelID == first.id)

        // Cancelled before the task first runs, so nothing is requested from the network.
        coordinator.modelCenter.cancelDownload()
        for _ in 0..<200 where coordinator.modelCenter.downloadingModelID != nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(coordinator.modelCenter.downloadingModelID == nil)
        #expect(coordinator.modelCenter.wasLastDownloadCancelled)
    }
}
