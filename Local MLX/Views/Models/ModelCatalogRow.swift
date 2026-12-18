import SwiftUI

struct ModelCatalogRow: View {
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 15
    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let isHydratingMetadata: Bool
    let progress: ModelCenterDownloadProgress?
    var hasDownloadFailed: Bool = false
    let onSelectCard: () -> Void
    let onUseInstalled: (LocalModel) -> Void
    let onDownload: () -> Void
    let onCancel: () -> Void
    var onRetry: (() -> Void)? = nil

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    rowIdentity
                    Spacer(minLength: LocalMLXTheme.Spacing.md)
                    actionControl
                }

                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                    rowIdentity
                    HStack {
                        Spacer()
                        actionControl
                    }
                }
            }

            LocalMLXFlowLayout(spacing: 6, lineSpacing: 6) {
                specBadge(
                    localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale),
                    tint: .secondary,
                    wash: LocalMLXTheme.subtleFill
                )

                if let quant = ModelCenterCatalogPolicy.quantizationLabel(for: model.id) {
                    specBadge(quant, tint: LocalMLXTheme.accent, wash: LocalMLXTheme.accentWash)
                }

                if let paramCount = model.parameterCount {
                    specBadge(
                        ModelCenterCatalogPolicy.formattedParameterCount(paramCount),
                        tint: .secondary,
                        wash: LocalMLXTheme.subtleFill
                    )
                }

                if let architecture = model.architecture {
                    specBadge(architecture, tint: .secondary, wash: LocalMLXTheme.subtleFill)
                }

                specBadge(
                    ModelCenterCatalogPolicy.fileFormatSummary(for: model.downloadFiles),
                    tint: .secondary,
                    wash: LocalMLXTheme.subtleFill
                )

                if let license = model.license {
                    specBadge(license, tint: .secondary, wash: LocalMLXTheme.subtleFill)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    LocalMLXFlowLayout(spacing: 12, lineSpacing: 6) {
                        metadataItems
                    }
                    Spacer(minLength: 8)
                    hubLinkView
                }

                VStack(alignment: .leading, spacing: 6) {
                    LocalMLXFlowLayout(spacing: 10, lineSpacing: 6) {
                        metadataItems
                    }
                    hubLinkView
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if hasDownloadFailed && !isDownloading {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "Download Failed",
                    message: localizedString("This download did not finish. Cached files can be reused when you retry.", locale: locale),
                    actionTitle: onRetry != nil ? "Retry Download" : nil,
                    onAction: onRetry
                )
            }

            if isDownloading {
                ModelDownloadProgressSection(
                    progress: progress,
                    isFinalizingDownload: isFinalizingDownload,
                    locale: locale
                )
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
    }

    private var rowIdentity: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: model.kind == .vision ? "eye.fill" : "cpu.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 40, height: 40)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
                        .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Button(action: onSelectCard) {
                    Text(model.title)
                        .font(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .help("View model details")
                .accessibilityHint("Opens model details.")

                Text(model.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    @ViewBuilder
    private var actionControl: some View {
        if let installedModel {
            Button {
                onUseInstalled(installedModel)
            } label: {
                Label("Use in Chat", systemImage: "bubble.left.and.bubble.right")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        } else if isDownloading {
            if isFinalizingDownload {
                LocalMLXStatusPill(title: "Installing Model", symbol: "arrow.down.circle")
            } else {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        } else if hasDownloadFailed, let onRetry {
            Button(action: onRetry) {
                Label("Retry Download", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.warningTint)
            .controlSize(.small)
            .disabled(isAnyDownloadInProgress)
        } else if model.cachedPartialBytes > 0 {
            Button(action: onDownload) {
                Label(
                    "Resume (\(model.cachedPartialBytes.formatted(.byteCount(style: .file))))",
                    systemImage: "arrow.clockwise.circle"
                )
            }
            .buttonStyle(.bordered)
            .tint(.orange)
            .controlSize(.small)
            .disabled(isAnyDownloadInProgress)
        } else {
            Button(action: onDownload) {
                Label("Download", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.bordered)
            .tint(LocalMLXTheme.accent)
            .controlSize(.small)
            .disabled(isAnyDownloadInProgress)
        }
    }

    @ViewBuilder
    private var metadataItems: some View {
        if let size = model.estimatedSizeBytes, size > 0 {
            Label(size.formatted(.byteCount(style: .file)), systemImage: "internaldrive")
                .fontWeight(.medium)
                .foregroundStyle(.primary)
        } else if isHydratingMetadata {
            HStack(spacing: 4) {
                ProgressView()
                    .controlSize(.mini)
                Text("Checking size…")
            }
        } else {
            Label("Size unknown", systemImage: "internaldrive")
        }

        if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: model.estimatedWeightBytes) {
            let formattedRAM = requiredRAM.formatted(.byteCount(style: .memory))
            Label("Est. RAM ~\(formattedRAM)", systemImage: "memorychip")
                .monospacedDigit()
        }

        let memoryFit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: model.estimatedWeightBytes,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
        Label(
            localizedString(String.LocalizationValue(memoryFit.titleKey), locale: locale),
            systemImage: memoryFitSymbol(for: memoryFit)
        )
        .foregroundStyle(memoryFitColor(for: memoryFit))

        if let estimatedTPS = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
            let formattedTPS = estimatedTPS.formatted(.number.precision(.fractionLength(0)).locale(locale))
            Label("Est. ~\(formattedTPS) tok/s", systemImage: "bolt")
                .help("Rough theoretical decode ceiling from unified memory bandwidth (\(AppleSiliconHardwareProfile.current.chipName)). Actual performance varies.")
        }

        if let contextTokens = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
            let formattedContext = contextTokens.formatted(.number.notation(.compactName).locale(locale))
            Label("Est. \(formattedContext) ctx", systemImage: "arrow.left.and.right")
        } else if let maxContext = model.maximumContextTokens {
            let formattedMax = maxContext.formatted(.number.notation(.compactName).locale(locale))
            Label("Max \(formattedMax) ctx", systemImage: "arrow.left.and.right")
        }

        if let downloads = model.downloads {
            let formattedDownloads = downloads.formatted(.number.notation(.compactName).locale(locale))
            Label(formattedDownloads, systemImage: "arrow.down")
        }

        if let likes = model.likes {
            let formattedLikes = likes.formatted(.number.notation(.compactName).locale(locale))
            Label(formattedLikes, systemImage: "heart")
        }
    }

    private func specBadge(_ text: String, tint: Color, wash: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(wash, in: Capsule())
    }

    @ViewBuilder
    private var hubLinkView: some View {
        if let url = model.hubURL {
            Link(destination: url) {
                Label("Hugging Face", systemImage: "arrow.up.right.square")
            }
        }
    }

    private func memoryFitSymbol(for fit: ModelMemoryFit) -> String {
        switch fit {
        case .likelyFits: "checkmark.circle"
        case .tight: "exclamationmark.circle"
        case .mayExceed: "xmark.circle"
        case .unknown: "questionmark.circle"
        }
    }

    private func memoryFitColor(for fit: ModelMemoryFit) -> Color {
        switch fit {
        case .likelyFits: LocalMLXTheme.successTint
        case .tight: LocalMLXTheme.warningTint
        case .mayExceed: LocalMLXTheme.dangerTint
        case .unknown: .secondary
        }
    }
}

#Preview("Model Catalog Row") {
    ModelCatalogRow(
        model: ModelCatalogEntry(
            id: "mlx-community/Qwen3-4B-4bit",
            kind: .text,
            author: "mlx-community",
            revision: "main",
            downloadFiles: ["config.json", "model.safetensors", "tokenizer.json"],
            estimatedSizeBytes: 2_350_000_000,
            estimatedWeightBytes: 2_300_000_000,
            parameterCount: 4_000_000_000,
            license: "apache-2.0",
            maximumContextTokens: 32_768,
            estimatedKVCacheBytesPerToken: nil,
            downloads: 42_500,
            likes: 180,
            architecture: "qwen3"
        ),
        installedModel: nil,
        isDownloading: true,
        isAnyDownloadInProgress: true,
        isFinalizingDownload: false,
        isHydratingMetadata: false,
        progress: ModelCenterDownloadProgress(
            completedBytes: 1_520_000_000,
            totalBytes: 2_350_000_000,
            transferRateBytesPerSecond: 48_000_000,
            secondsSinceLastByteUpdate: 0.2,
            secondsSinceTransferStarted: 31,
            stage: .downloading,
            currentFileName: "model.safetensors"
        ),
        onSelectCard: {},
        onUseInstalled: { _ in },
        onDownload: {},
        onCancel: {}
    )
    .padding()
    .frame(width: 680)
}

#Preview("Download Progress Stages") {
    let entry = ModelCatalogEntry(
        id: "mlx-community/Qwen3-8B-4bit",
        kind: .text,
        author: "mlx-community",
        revision: "main",
        downloadFiles: ["config.json", "model-00001-of-00002.safetensors", "model-00002-of-00002.safetensors", "tokenizer.json"],
        estimatedSizeBytes: 4_623_782_544,
        estimatedWeightBytes: 4_550_000_000,
        parameterCount: 8_200_000_000,
        license: "apache-2.0",
        maximumContextTokens: 32_768,
        estimatedKVCacheBytesPerToken: nil,
        downloads: 94_000,
        likes: 410
    )
    VStack(spacing: 14) {
        ModelCatalogRow(
            model: entry,
            installedModel: nil,
            isDownloading: true,
            isAnyDownloadInProgress: true,
            isFinalizingDownload: false,
            isHydratingMetadata: false,
            progress: ModelCenterDownloadProgress(
                completedBytes: 15_947_370,
                totalBytes: 4_623_782_544,
                transferRateBytesPerSecond: nil,
                secondsSinceLastByteUpdate: 0.2,
                secondsSinceTransferStarted: 0.5,
                stage: .downloading
            ),
            onSelectCard: {},
            onUseInstalled: { _ in },
            onDownload: {},
            onCancel: {}
        )
        ModelCatalogRow(
            model: entry,
            installedModel: nil,
            isDownloading: true,
            isAnyDownloadInProgress: true,
            isFinalizingDownload: false,
            isHydratingMetadata: false,
            progress: ModelCenterDownloadProgress(
                completedBytes: 1_942_000_000,
                totalBytes: 4_623_782_544,
                transferRateBytesPerSecond: 48_200_000,
                secondsSinceLastByteUpdate: 0.1,
                secondsSinceTransferStarted: 40,
                stage: .downloading,
                currentFileName: "model-00001-of-00002.safetensors"
            ),
            onSelectCard: {},
            onUseInstalled: { _ in },
            onDownload: {},
            onCancel: {}
        )
    }
    .padding()
    .frame(width: 680)
}

struct ModelDownloadProgressSection: View {
    let progress: ModelCenterDownloadProgress?
    let isFinalizingDownload: Bool
    let locale: Locale

    var body: some View {
        if let progress {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(progress.stage.displayTitle)
                        .font(.caption.weight(.semibold))
                    if let currentFile = progress.currentFileName {
                        Text(currentFile)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    if let percentText = progress.formattedPercentage(locale: locale) {
                        Text(percentText)
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(LocalMLXTheme.accent)
                    }
                }

                if let fraction = progress.displayFraction {
                    ProgressView(value: fraction)
                        .tint(LocalMLXTheme.accent)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }

                HStack(spacing: 8) {
                    if let byteText = progress.formattedByteProgress(locale: locale) {
                        Text(byteText)
                            .monospacedDigit()
                    } else {
                        Text("Calculating download size…")
                    }
                    Spacer(minLength: 0)
                    if let rateText = progress.formattedSpeed(locale: locale) {
                        if let etaText = progress.formattedETA(locale: locale) {
                            Text("\(rateText) · \(etaText)")
                                .monospacedDigit()
                        } else {
                            Text(rateText)
                                .monospacedDigit()
                        }
                    } else if progress.isCalculatingSpeed {
                        Text("Calculating speed…")
                    } else if progress.isWaitingForData {
                        Text("Waiting for data…")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                let inactiveDuration = progress.secondsSinceLastByteUpdate
                    ?? progress.secondsSinceTransferStarted
                if progress.stage == .downloading && inactiveDuration >= 60 {
                    Label(
                        progress.completedBytes == 0
                            ? "Waiting for the first data from the model host."
                            : "No new data has arrived for over a minute.",
                        systemImage: "clock"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
        } else if isFinalizingDownload {
            ProgressView("Installing model…")
                .controlSize(.small)
        } else {
            ProgressView("Preparing download…")
                .controlSize(.small)
        }
    }
}
