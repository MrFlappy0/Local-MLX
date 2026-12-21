import SwiftUI

struct ModelCatalogDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let progress: ModelCenterDownloadProgress?
    var hasDownloadFailed: Bool = false
    let onDownload: () -> Void
    let onCancel: () -> Void
    var onRetry: (() -> Void)? = nil
    let onUseInstalled: (LocalModel) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                    headerSection
                    actionsAndProgressSection
                    compatibilitySection
                    repositoryMetadataSection
                    filesSection
                }
                .padding(24)
            }
            .background(LocalMLXTheme.canvasBackground)
            .navigationTitle("Model Details")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 640, minHeight: 480, idealHeight: 620)
        #endif
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            Text(model.title)
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)

            Text(model.id)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            LocalMLXFlowLayout(spacing: 6, lineSpacing: 6) {
                summaryChip(
                    localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale),
                    tint: LocalMLXTheme.accent,
                    wash: LocalMLXTheme.accentWash
                )
                if let quant = ModelCenterCatalogPolicy.quantizationLabel(for: model.id) {
                    summaryChip(quant, tint: LocalMLXTheme.accent, wash: LocalMLXTheme.accentWash)
                }
                if let paramCount = model.parameterCount {
                    summaryChip(
                        ModelCenterCatalogPolicy.formattedParameterCount(paramCount),
                        tint: .secondary,
                        wash: LocalMLXTheme.subtleFill
                    )
                }
                if let architecture = model.architecture {
                    summaryChip(architecture, tint: .secondary, wash: LocalMLXTheme.subtleFill)
                }
                if let license = model.license {
                    summaryChip(license, tint: .secondary, wash: LocalMLXTheme.subtleFill)
                }
            }
        }
    }

    private var actionsAndProgressSection: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            if hasDownloadFailed && !isDownloading {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "Download Failed",
                    message: localizedString("The previous download attempt did not complete. Cached files remain reusable when you retry.", locale: locale),
                    actionTitle: onRetry != nil ? "Retry Download" : nil,
                    onAction: onRetry
                )
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    primaryActionButton
                    hubLinkButton
                }
                VStack(alignment: .leading, spacing: 10) {
                    primaryActionButton
                    hubLinkButton
                }
            }

            if isDownloading {
                ModelDownloadProgressSection(
                    progress: progress,
                    isFinalizingDownload: isFinalizingDownload,
                    locale: locale
                )
            }
        }
    }

    @ViewBuilder
    private var primaryActionButton: some View {
        if let installedModel {
            Button {
                onUseInstalled(installedModel)
            } label: {
                Label("Use in Chat", systemImage: "bubble.left.and.bubble.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.accent)
            .controlSize(.large)
        } else if isDownloading {
            if isFinalizingDownload {
                LocalMLXStatusPill(title: "Installing Model", symbol: "arrow.down.circle")
            } else {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        } else if hasDownloadFailed, let onRetry {
            Button(action: onRetry) {
                Label("Retry Download", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.warningTint)
            .controlSize(.large)
            .disabled(isAnyDownloadInProgress)
        } else {
            Button(action: onDownload) {
                Label(
                    model.cachedPartialBytes > 0
                        ? "Resume (\(model.cachedPartialBytes.formatted(.byteCount(style: .file))))"
                        : "Download",
                    systemImage: model.cachedPartialBytes > 0 ? "arrow.clockwise.circle" : "arrow.down.circle"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.accent)
            .controlSize(.large)
            .disabled(isAnyDownloadInProgress)
        }
    }

    @ViewBuilder
    private var hubLinkButton: some View {
        if let url = model.hubURL {
            Link(destination: url) {
                Label("View on Hugging Face", systemImage: "safari")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private var compatibilitySection: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            LocalMLXSectionHeader(
                "Compatibility & Hardware Estimates",
                subtitle: "Pre-checks inspect repository metadata only. Loadability is validated by MLX when loaded."
            )

            LocalMLXInlineNotice(
                tone: .info,
                title: "Pre-Check Estimates Only",
                message: localizedString("Repository checks verify config.json, tokenizer, and safetensors weights. They cannot promise that MLX will load this model cleanly until loading runs on this device.", locale: locale)
            )

            VStack(alignment: .leading, spacing: 0) {
                let memoryFit = ModelCenterCatalogPolicy.memoryFit(
                    weightBytes: model.estimatedWeightBytes,
                    physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
                )
                detailRow(
                    "Estimated memory fit",
                    value: localizedString(String.LocalizationValue(memoryFit.titleKey), locale: locale)
                )

                if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: model.estimatedWeightBytes) {
                    detailRow("Estimated RAM", value: "~\(requiredRAM.formatted(.byteCount(style: .memory)))")
                } else {
                    detailRow("Estimated RAM", value: localizedString("Unknown", locale: locale))
                }

                if let estimatedTPS = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
                    let formattedTPS = estimatedTPS.formatted(.number.precision(.fractionLength(0)).locale(locale))
                    detailRow("Estimated decode ceiling", value: "~\(formattedTPS) tok/s (\(AppleSiliconHardwareProfile.current.chipName))")
                }

                if let contextTokens = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
                    detailRow("Estimated usable context", value: "\(contextTokens.formatted()) tokens")
                }

                if let maxContext = model.maximumContextTokens {
                    detailRow("Model max context", value: "\(maxContext.formatted()) tokens")
                }

                if model.cachedPartialBytes > 0 {
                    detailRow(
                        "Cached partial download",
                        value: model.cachedPartialBytes.formatted(.byteCount(style: .file))
                    )
                }
            }
            .padding(.horizontal, 14)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
        }
    }

    private var repositoryMetadataSection: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            LocalMLXSectionHeader("Repository & Formats")

            VStack(alignment: .leading, spacing: 0) {
                detailRow(
                    "Model type",
                    value: localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale)
                )
                if let author = model.author {
                    detailRow("Author", value: author)
                }
                if let pipelineTag = model.pipelineTag {
                    detailRow("Pipeline", value: pipelineTag)
                }
                if let architecture = model.architecture {
                    detailRow("Architecture", value: architecture)
                }
                if !model.languages.isEmpty {
                    detailRow("Languages", value: model.languages.joined(separator: ", "))
                }
                if !model.baseModels.isEmpty {
                    detailRow("Base models", value: model.baseModels.joined(separator: ", "))
                }
                if let license = model.license {
                    detailRow("License", value: license)
                }
                if let quant = ModelCenterCatalogPolicy.quantizationLabel(for: model.id) {
                    detailRow("Quantization", value: quant)
                }
                if let paramCount = model.parameterCount {
                    detailRow("Parameters", value: ModelCenterCatalogPolicy.formattedParameterCount(paramCount))
                }
                detailRow(
                    "Formats",
                    value: ModelCenterCatalogPolicy.fileFormatSummary(for: model.downloadFiles)
                )
                detailRow(
                    "Download size",
                    value: (model.estimatedSizeBytes ?? 0) > 0
                        ? (model.estimatedSizeBytes ?? 0).formatted(.byteCount(style: .file))
                        : localizedString("Unknown", locale: locale)
                )
                detailRow(
                    "Weights size",
                    value: (model.estimatedWeightBytes ?? 0) > 0
                        ? (model.estimatedWeightBytes ?? 0).formatted(.byteCount(style: .file))
                        : localizedString("Unknown", locale: locale)
                )
                detailRow("Files selected", value: "\(model.downloadFiles.count)")
                if let downloads = model.downloads {
                    detailRow("Downloads", value: downloads.formatted(.number.notation(.compactName).locale(locale)))
                }
                if let likes = model.likes {
                    detailRow("Likes", value: likes.formatted(.number.notation(.compactName).locale(locale)))
                }
                detailRow("Revision", value: model.revision)
            }
            .padding(.horizontal, 14)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)

            if !model.tags.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Repository tags")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    LocalMLXFlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(model.tags, id: \.self) { tag in
                            summaryChip(tag, tint: .secondary, wash: LocalMLXTheme.subtleFill)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            }
        }
    }

    private var filesSection: some View {
        DisclosureGroup("Download files (\(model.downloadFiles.count))") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.downloadFiles, id: \.self) { file in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(file)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                        Spacer(minLength: 8)
                        if let size = model.selectedFileSizes[file] {
                            Text(size.formatted(.byteCount(style: .file)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Size unknown")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.top, 8)
        }
        .font(.subheadline.weight(.medium))
        .padding(14)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
    }

    private func summaryChip(_ text: String, tint: Color, wash: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(wash, in: Capsule())
    }

    private func detailRow(_ label: LocalizedStringKey, value: String) -> some View {
        Group {
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label)
                        .foregroundStyle(.secondary)
                    valueText(value)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(label)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    valueText(value)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .font(.subheadline)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
    }

    private func valueText(_ value: String) -> some View {
        Text(value)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

#Preview("Model Details") {
    ModelCatalogDetailSheet(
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
        onUseInstalled: { _ in }
    )
}

#Preview("Model Details, downloading") {
    ModelCatalogDetailSheet(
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
        onUseInstalled: { _ in }
    )
}
