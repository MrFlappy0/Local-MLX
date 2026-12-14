import SwiftUI

struct ModelCatalogRow: View {
    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let isHydratingMetadata: Bool
    let progress: ModelCenterDownloadProgress?
    let onSelectCard: () -> Void
    let onUseInstalled: (LocalModel) -> Void
    let onDownload: () -> Void
    let onCancel: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: model.kind == .vision ? "eye.fill" : "cpu.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 40, height: 40)
                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(model.title)
                            .font(.headline)
                            .lineLimit(1)
                            .truncationMode(.middle)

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

                        if let license = model.license {
                            specBadge(
                                license,
                                tint: .secondary,
                                wash: LocalMLXTheme.subtleFill
                            )
                        }
                    }

                    Text(model.id)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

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

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    metadataItems
                    Spacer(minLength: 0)
                    hubLinkView
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        metadataItems
                    }
                    hubLinkView
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            if isDownloading {
                downloadProgressView
            }
        }
        .padding(16)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
        .contentShape(RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous))
        .onTapGesture(perform: onSelectCard)
    }

    @ViewBuilder
    private var metadataItems: some View {
        if let size = model.estimatedSizeBytes, size > 0 {
            Label(size.formatted(.byteCount(style: .file)), systemImage: "internaldrive")
                .fontWeight(.medium)
                .foregroundStyle(.primary)
        } else if isHydratingMetadata {
            ProgressView()
                .controlSize(.mini)
        }

        if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: model.estimatedWeightBytes) {
            let formattedRAM = requiredRAM.formatted(.byteCount(style: .memory))
            Label("~\(formattedRAM) RAM", systemImage: "memorychip")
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
            Label("~\(formattedTPS) tok/s", systemImage: "bolt")
                .help("Rough theoretical decode ceiling from unified memory bandwidth (\(AppleSiliconHardwareProfile.current.chipName)).")
        }

        if let contextTokens = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
            let formattedContext = contextTokens.formatted(.number.notation(.compactName).locale(locale))
            Label("\(formattedContext) tok", systemImage: "arrow.left.and.right")
        }

        Label(
            localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale),
            systemImage: model.kind == .vision ? "eye" : "text.alignleft"
        )

        if let downloads = model.downloads {
            let formattedDownloads = downloads.formatted(.number.notation(.compactName).locale(locale))
            Label(formattedDownloads, systemImage: "arrow.down")
        }
    }

    private func specBadge(_ text: String, tint: Color, wash: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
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

    @ViewBuilder
    private var downloadProgressView: some View {
        if isFinalizingDownload {
            ProgressView("Installing Model")
                .controlSize(.small)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let progress, let fraction = progress.fractionCompleted {
                    ProgressView(value: fraction)
                } else {
                    ProgressView("Downloading snapshot")
                        .controlSize(.small)
                }

                if let progress {
                    HStack(spacing: 10) {
                        Text("\(progress.completedBytes.formatted(.byteCount(style: .file))) of \(progress.totalBytes.formatted(.byteCount(style: .file)))")
                            .monospacedDigit()
                        Spacer(minLength: 0)
                        if let rate = progress.transferRateBytesPerSecond {
                            Text("\(Int64(rate).formatted(.byteCount(style: .file)))/s")
                                .monospacedDigit()
                        }
                        if let remaining = progress.estimatedRemainingTime {
                            Text("About \(Int((remaining / 60).rounded(.up))) min remaining")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    let inactiveDuration = progress.secondsSinceLastByteUpdate
                        ?? progress.secondsSinceTransferStarted
                    if inactiveDuration >= 60 {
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
        case .likelyFits: .green
        case .tight: .orange
        case .mayExceed: .red
        case .unknown: .secondary
        }
    }
}

