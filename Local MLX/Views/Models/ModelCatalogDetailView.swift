import SwiftUI

/// Everything about one repository: the one action, what it takes in memory, then the details.
/// Used as the detail column of the catalog and, on narrow layouts, inside `ModelCatalogDetailSheet`.
struct ModelCatalogDetailView: View {
    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let progress: ModelCenterDownloadProgress?
    var hasDownloadFailed = false
    let onDownload: () -> Void
    let onCancel: () -> Void
    var onRetry: (() -> Void)? = nil
    let onUseInstalled: (LocalModel) -> Void
    var loadsReadme = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var readme: String?
    @State private var isLoadingReadme = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                header
                ModelDetailActionSection(
                    model: model,
                    installedModel: installedModel,
                    isDownloading: isDownloading,
                    isAnyDownloadInProgress: isAnyDownloadInProgress,
                    isFinalizingDownload: isFinalizingDownload,
                    progress: progress,
                    hasDownloadFailed: hasDownloadFailed,
                    onDownload: onDownload,
                    onCancel: onCancel,
                    onRetry: onRetry,
                    onUseInstalled: onUseInstalled
                )
                ModelDetailMemorySection(model: model)
                ModelDetailFacts(model: model)
                readmeCard
            }
            .padding(LocalMLXTheme.Spacing.xl)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(LocalMLXTheme.Surface.canvas)
        .task(id: model.id) {
            readme = nil
            guard loadsReadme else { return }
            isLoadingReadme = true
            let text = await ModelReadmeLoader.load(repositoryID: model.id, revision: model.revision)
            guard !Task.isCancelled else { return }
            readme = text
            isLoadingReadme = false
        }
    }

    private var header: some View {
        // With very large text the icon goes above, so the name is not broken mid-word.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: LocalMLXTheme.Spacing.md))
            : AnyLayout(HStackLayout(alignment: .top, spacing: LocalMLXTheme.Spacing.lg))
        return layout {
            ModelFamilyIcon(repositoryID: model.id, size: 56)
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                Text(verbatim: model.title)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: model.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .textSelection(.enabled)
                if let url = model.hubURL {
                    Link(destination: url) {
                        Label("View on Hugging Face", systemImage: "arrow.up.right.square")
                    }
                    .font(.caption)
                }
                if !model.capabilities.isEmpty {
                    LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.md, lineSpacing: LocalMLXTheme.Spacing.xs) {
                        ForEach(model.capabilities) { ModelCapabilityBadge(capability: $0) }
                    }
                    .padding(.top, LocalMLXTheme.Spacing.xs)
                }
            }
        }
    }

    @ViewBuilder
    private var readmeCard: some View {
        if isLoadingReadme {
            ModelDetailCard(title: "Model Card") {
                ProgressView()
                    .controlSize(.small)
            }
        } else if let readme {
            ModelDetailCard(title: "Model Card") {
                MarkdownMessageView(text: readme, isStreaming: false, onPreviewArtifact: { _ in })
            }
        }
    }
}

#Preview("Model Details") {
    ModelCatalogDetailView(
        model: ModelCatalogEntry(
            id: "mlx-community/Qwen3-4B-4bit",
            kind: .text,
            author: "mlx-community",
            revision: "main",
            downloadFiles: ["config.json", "model.safetensors", "tokenizer.json"],
            selectedFileSizes: ["model.safetensors": 2_300_000_000],
            estimatedSizeBytes: 2_350_000_000,
            estimatedWeightBytes: 2_300_000_000,
            parameterCount: 4_000_000_000,
            license: "apache-2.0",
            maximumContextTokens: 32_768,
            estimatedKVCacheBytesPerToken: nil,
            downloads: 42_500,
            likes: 180,
            architecture: "qwen3",
            languages: ["en", "fr"],
            tags: ["mlx", "text-generation", "4-bit"]
        ),
        installedModel: nil,
        isDownloading: false,
        isAnyDownloadInProgress: false,
        isFinalizingDownload: false,
        progress: nil,
        onDownload: {},
        onCancel: {},
        onUseInstalled: { _ in },
        loadsReadme: false
    )
}

#Preview("Model Details, downloading") {
    ModelCatalogDetailView(
        model: ModelCatalogEntry(
            id: "mlx-community/Qwen3-8B-4bit",
            kind: .text,
            author: "mlx-community",
            revision: "main",
            downloadFiles: ["config.json", "model-00001-of-00002.safetensors", "model-00002-of-00002.safetensors", "tokenizer.json"],
            estimatedSizeBytes: 4_623_782_544,
            estimatedWeightBytes: 4_550_000_000,
            parameterCount: 8_200_000_000,
            license: "apache-2.0",
            cachedPartialBytes: 15_947_370,
            maximumContextTokens: 32_768,
            estimatedKVCacheBytesPerToken: nil,
            downloads: 94_000,
            likes: 410
        ),
        installedModel: nil,
        isDownloading: true,
        isAnyDownloadInProgress: true,
        isFinalizingDownload: false,
        progress: ModelCenterDownloadProgress(
            completedBytes: 1_520_000_000,
            totalBytes: 4_623_782_544,
            transferRateBytesPerSecond: 48_000_000,
            secondsSinceLastByteUpdate: 0.2,
            secondsSinceTransferStarted: 31,
            stage: .downloading,
            currentFileName: "model-00001-of-00002.safetensors"
        ),
        onDownload: {},
        onCancel: {},
        onUseInstalled: { _ in },
        loadsReadme: false
    )
}
