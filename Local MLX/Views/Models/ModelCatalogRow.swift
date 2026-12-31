import SwiftUI

/// Compact result row. Actions and details live in `ModelCatalogDetailView`.
struct ModelCatalogRow: View {
    let model: ModelCatalogEntry
    let isInstalled: Bool
    let isDownloading: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: onSelect) {
            ModelRow(repositoryID: model.id, title: model.title) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: facts)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        .monospacedDigit()
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    fit
                    if dynamicTypeSize.isAccessibilitySize { badges }
                }
            } accessory: {
                VStack(alignment: .trailing, spacing: LocalMLXTheme.Spacing.xs) {
                    // With very large text the size joins the facts and the badges go under
                    // the verdict, so the name keeps the width.
                    if !dynamicTypeSize.isAccessibilitySize {
                        if let size {
                            Text(verbatim: size)
                                .font(LocalMLXTheme.Typography.readout)
                                .foregroundStyle(LocalMLXTheme.Ink.primary)
                        }
                        badges
                    }
                }
            }
            .padding(.vertical, LocalMLXTheme.Spacing.sm)
        }
        .buttonStyle(.gaugeRow(isSelected: isSelected))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var badges: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            ForEach(model.capabilities) {
                ModelCapabilityBadge(capability: $0, showsTitle: false)
            }
            status
        }
    }

    /// The gauge first, at one width, so rows compare at a glance; the verdict under it, never cut.
    private var fit: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
            ModelRowGauge(
                weightBytes: model.estimatedWeightBytes,
                kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken,
                showsWarningSymbol: false
            )?
            .frame(width: 96)
            FitVerdictLabel(
                weightBytes: model.estimatedWeightBytes,
                kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
            )
            // Not the row style of the button: it greys the icon and cuts the title.
            .labelStyle(.titleAndIcon)
            .fixedSize(horizontal: false, vertical: true)
            // The gauge already speaks the verdict and the estimate.
            .accessibilityHidden(model.estimatedWeightBytes != nil)
        }
    }

    @ViewBuilder
    private var status: some View {
        if isDownloading {
            ProgressView()
                .controlSize(.mini)
                .accessibilityLabel("Downloading")
        } else if isInstalled {
            Image(systemName: "checkmark.circle.fill")
                .accessibilityLabel("Installed")
        }
    }

    private var size: String? {
        guard let size = model.estimatedSizeBytes, size > 0 else { return nil }
        return formattedBytes(size, style: .file)
    }

    private var facts: String {
        var parts = [model.author ?? model.id.split(separator: "/").first.map(String.init) ?? ""]
        if let parameters = model.parameterCount {
            parts.append(ModelCenterCatalogPolicy.formattedParameterCount(parameters))
        }
        if let quantization = model.quantizationLabel {
            parts.append(quantization)
        }
        if dynamicTypeSize.isAccessibilitySize, let size {
            parts.append(size)
        }
        if !model.hasChatTemplate {
            parts.append(localizedString("Base model"))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

#Preview("Model Catalog Row") {
    let model = ModelCatalogEntry(
        id: "mlx-community/Qwen3-4B-4bit",
        kind: .text,
        author: "mlx-community",
        revision: "main",
        downloadFiles: ["config.json", "model.safetensors", "tokenizer.json"],
        estimatedSizeBytes: 2_350_000_000,
        estimatedWeightBytes: 2_300_000_000,
        parameterCount: 4_000_000_000,
        maximumContextTokens: 32_768,
        estimatedKVCacheBytesPerToken: nil,
        downloads: 42_500,
        likes: 180
    )
    // Scrolls like the catalog, so large text is not squeezed by the canvas height.
    ScrollView {
        VStack(spacing: 2) {
            ModelCatalogRow(model: model, isInstalled: false, isDownloading: false, isSelected: true, onSelect: {})
            ModelCatalogRow(model: model, isInstalled: true, isDownloading: false, isSelected: false, onSelect: {})
        }
        .padding()
    }
    .frame(width: 320)
}
