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
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onUseInstalled: (LocalModel) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.title)
                            .font(.title2.weight(.bold))
                        Text(model.id)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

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
                        if let size = model.estimatedSizeBytes, size > 0 {
                            detailRow("Download size", value: size.formatted(.byteCount(style: .file)))
                        }
                        if let weightBytes = model.estimatedWeightBytes, weightBytes > 0 {
                            detailRow("Weights size", value: weightBytes.formatted(.byteCount(style: .file)))
                        }
                        if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: model.estimatedWeightBytes) {
                            detailRow("Estimated RAM", value: "~\(requiredRAM.formatted(.byteCount(style: .memory)))")
                        }
                        if let estimatedTPS = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
                            let formattedTPS = estimatedTPS.formatted(.number.precision(.fractionLength(0)).locale(locale))
                            detailRow("Theoretical speed", value: "~\(formattedTPS) tok/s (\(AppleSiliconHardwareProfile.current.chipName))")
                        }

                        if let contextTokens = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
                            detailRow("Estimated context", value: "\(contextTokens.formatted()) tokens")
                        }
                        detailRow("Files selected", value: "\(model.downloadFiles.count)")
                        if let downloads = model.downloads {
                            detailRow("Downloads", value: downloads.formatted(.number.notation(.compactName).locale(locale)))
                        }
                        if let likes = model.likes {
                            detailRow("Likes", value: likes.formatted(.number.notation(.compactName).locale(locale)))
                        }
                        detailRow("Revision", value: model.revision)
                        let memoryFit = ModelCenterCatalogPolicy.memoryFit(
                            weightBytes: model.estimatedWeightBytes,
                            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
                        )
                        detailRow(
                            "Estimated memory fit",
                            value: localizedString(String.LocalizationValue(memoryFit.titleKey), locale: locale)
                        )
                    }
                    if !model.tags.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Repository tags")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(model.tags.joined(separator: " · "))
                                .font(.caption)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            LocalMLXTheme.outline.frame(height: 1)
                        }
                    }
                    DisclosureGroup("Download files") {
                        VStack(alignment: .leading, spacing: 6) {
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
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .font(.subheadline)
                    HStack(spacing: 12) {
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

                        if let url = model.hubURL {
                            Link(destination: url) {
                                Label("View on Hugging Face", systemImage: "safari")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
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
                .padding(24)
            }
            .navigationTitle("Model Details")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 400)
        #endif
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
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private func valueText(_ value: String) -> some View {
        Text(value)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}
