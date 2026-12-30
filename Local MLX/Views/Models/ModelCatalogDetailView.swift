import SwiftUI

/// Everything about one repository: download options, details, hardware estimates and model card.
/// Used as the detail column of the catalog and, on narrow layouts, inside `ModelCatalogDetailSheet`.
struct ModelCatalogDetailView: View {
    @Environment(\.locale) private var locale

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

    @State private var readme: String?
    @State private var isLoadingReadme = false
    @State private var showsTechnicalDetails = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                header
                downloadCard
                detailsCard
                filesSection
                readmeCard
            }
            .padding(LocalMLXTheme.Spacing.xl)
            .frame(maxWidth: 760, alignment: .leading)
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
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            HStack(alignment: .top, spacing: 14) {
                ModelFamilyIcon(repositoryID: model.id, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: model.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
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
                }
            }
            LocalMLXFlowLayout(spacing: 14, lineSpacing: 6) {
                if let downloads = model.downloads {
                    statistic(downloads.formatted(.number.notation(.compactName).locale(locale)), symbol: "arrow.down.circle", label: "Downloads")
                }
                if let likes = model.likes {
                    statistic(likes.formatted(.number.notation(.compactName).locale(locale)), symbol: "heart", label: "Likes")
                }
                if let updated = model.lastModified {
                    statistic(updated.formatted(.relative(presentation: .named).locale(locale)), symbol: "clock", label: "Updated")
                }
                if let license = model.license {
                    statistic(license, symbol: "doc.text", label: "License")
                }
            }
        }
    }

    private func statistic(_ value: String, symbol: String, label: LocalizedStringKey) -> some View {
        Label(value, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityValue(value)
    }

    private func card<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
    }

    private var downloadCard: some View {
        card("Download Options") {
            LocalMLXFlowLayout(spacing: 12, lineSpacing: 6) {
                Text(verbatim: "MLX")
                    .fontWeight(.semibold)
                if let quantization = model.quantizationLabel {
                    Text(verbatim: quantization)
                }
                if let size = model.estimatedSizeBytes, size > 0 {
                    Text(verbatim: formattedBytes(size, style: .file))
                }
                FitVerdictLabel(
                    weightBytes: model.estimatedWeightBytes,
                    kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
                )
            }
            .font(.subheadline)
            .monospacedDigit()

            requiredMemoryNote

            if !model.hasChatTemplate {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: localizedString("This repository has no chat template: it is a base model and answers poorly in a conversation.", locale: locale)
                )
            }

            if hasDownloadFailed && !isDownloading {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "Download Failed",
                    message: localizedString("The previous download attempt did not complete. Cached files remain reusable when you retry.", locale: locale),
                    actionTitle: onRetry != nil ? "Retry Download" : nil,
                    onAction: onRetry
                )
            }

            primaryActionButton

            if isDownloading {
                ModelDownloadProgressSection(
                    progress: progress,
                    isFinalizingDownload: isFinalizingDownload,
                    locale: locale
                )
            }
        }
    }

    /// Next to the warning, so the reader learns at once which Mac would be large enough.
    @ViewBuilder
    private var requiredMemoryNote: some View {
        if ModelCenterCatalogPolicy.memoryFit(
            weightBytes: model.estimatedWeightBytes,
            kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        ) == .mayExceed,
            let gigabytes = ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(
                weightBytes: model.estimatedWeightBytes,
                kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
            ) {
            HStack(spacing: 6) {
                Text("Minimum Mac memory")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Text(verbatim: formattedBytes(Int64(gigabytes) << 30, style: .memory))
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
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
            .localMLXProminentButton()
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
            .tint(LocalMLXTheme.warningFill)
            .controlSize(.large)
            .disabled(isAnyDownloadInProgress)
        } else {
            Button(action: onDownload) {
                Label(
                    model.cachedPartialBytes > 0
                        ? "Resume (\(formattedBytes(model.cachedPartialBytes, style: .file)))"
                        : "Download",
                    systemImage: model.cachedPartialBytes > 0 ? "arrow.clockwise.circle" : "arrow.down.circle"
                )
                .frame(maxWidth: .infinity)
            }
            .localMLXProminentButton()
            .controlSize(.large)
            .disabled(isAnyDownloadInProgress)
        }
    }

    /// Hub tags prefix the relation ("finetune:owner/name"); only the repository matters here.
    private var baseModelNames: String {
        let names = model.baseModels.compactMap { $0.split(separator: ":").last.map(String.init) }
        return Set(names).sorted().joined(separator: ", ")
    }

    private var detailsCard: some View {
        card("Details") {
            if !model.capabilities.isEmpty {
                LocalMLXFlowLayout(spacing: 12, lineSpacing: 4) {
                    ForEach(model.capabilities) { ModelCapabilityBadge(capability: $0) }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                detailRow("Model type", localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale))
                if let parameters = model.parameterCount {
                    detailRow("Parameters", ModelCenterCatalogPolicy.formattedParameterCount(parameters))
                }
                if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(
                    weightBytes: model.estimatedWeightBytes,
                    kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
                ) {
                    detailRow("Estimated RAM", "~\(formattedBytes(requiredRAM, style: .memory))")
                }
                if let gigabytes = ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(
                    weightBytes: model.estimatedWeightBytes,
                    kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
                ) {
                    detailRow("Minimum Mac memory", formattedBytes(Int64(gigabytes) << 30, style: .memory))
                }
                if let context = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
                    detailRow("Estimated usable context", "\(context.formatted()) tokens")
                }
                if let maximum = model.maximumContextTokens {
                    detailRow("Model max context", "\(maximum.formatted()) tokens")
                }
            }
            DisclosureGroup("Technical Details", isExpanded: $showsTechnicalDetails) {
                technicalDetails
            }
            .font(.subheadline.weight(.medium))
            Text("Repository checks verify config.json, tokenizer, and safetensors weights. They cannot promise that MLX will load this model cleanly until loading runs on this device.")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        }
    }

    private var technicalDetails: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let architecture = model.architecture {
                detailRow("Architecture", architecture)
            }
            detailRow("Formats", ModelCenterCatalogPolicy.fileFormatSummary(for: model.downloadFiles))
            if let mixture = model.mixtureOfExperts {
                detailRow("Experts", expertSummary(mixture))
            }
            if let tokensPerSecond = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
                let formatted = tokensPerSecond.formatted(.number.precision(.fractionLength(0)).locale(locale))
                detailRow("Estimated decode ceiling", "~\(formatted) tok/s (\(AppleSiliconHardwareProfile.current.chipName))")
            }
            if !model.languages.isEmpty {
                detailRow("Languages", model.languages.joined(separator: ", "))
            }
            if !model.baseModels.isEmpty {
                detailRow("Base models", baseModelNames)
            }
            detailRow("Revision", model.revision)
            if model.mixtureOfExperts != nil {
                Text("Mixture of experts: only some experts compute each token, but every weight still loads into memory.")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .padding(.top, LocalMLXTheme.Spacing.sm)
            }
        }
        .fontWeight(.regular)
    }

    private func expertSummary(_ mixture: MixtureOfExperts) -> String {
        let total = mixture.experts.formatted(.number.locale(locale))
        guard let active = mixture.activePerToken?.formatted(.number.locale(locale)) else { return total }
        return localizedString("\(active) of \(total) active", locale: locale)
    }

    private func detailRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Spacer(minLength: 8)
                Text(verbatim: value)
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Text(verbatim: value)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .monospacedDigit()
        .textSelection(.enabled)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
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
                            Text(formattedBytes(size, style: .file))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        } else {
                            Text("Size unknown")
                                .font(.caption)
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        }
                    }
                }
            }
            .padding(.top, 8)
        }
        .font(.subheadline.weight(.medium))
        .padding(14)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.control)
    }

    @ViewBuilder
    private var readmeCard: some View {
        if isLoadingReadme {
            card("Model Card") {
                ProgressView()
                    .controlSize(.small)
            }
        } else if let readme {
            card("Model Card") {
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
