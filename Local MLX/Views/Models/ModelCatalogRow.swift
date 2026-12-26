import SwiftUI

/// Compact result row. Actions and details live in `ModelCatalogDetailView`.
struct ModelCatalogRow: View {
    let model: ModelCatalogEntry
    let isInstalled: Bool
    let isDownloading: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                ModelFamilyIcon(repositoryID: model.id, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: model.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        status
                    }
                    HStack(spacing: 6) {
                        Text(verbatim: facts)
                            .font(.caption)
                            .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                            .monospacedDigit()
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if !model.capabilities.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(model.capabilities) { ModelCapabilityBadge(capability: $0, showsTitle: false) }
                            }
                            .padding(2)
                            .background(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.clear), in: Capsule())
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(
                isSelected ? LocalMLXTheme.accent : Color.clear,
                in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

    private var facts: String {
        var parts = [model.author ?? model.id.split(separator: "/").first.map(String.init) ?? ""]
        if let parameters = model.parameterCount {
            parts.append(ModelCenterCatalogPolicy.formattedParameterCount(parameters))
        }
        if let quantization = model.quantizationLabel {
            parts.append(quantization)
        }
        if let size = model.estimatedSizeBytes, size > 0 {
            parts.append(formattedBytes(size, style: .file))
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
    VStack(spacing: 2) {
        ModelCatalogRow(model: model, isInstalled: false, isDownloading: false, isSelected: true, onSelect: {})
        ModelCatalogRow(model: model, isInstalled: true, isDownloading: false, isSelected: false, onSelect: {})
    }
    .padding()
    .frame(width: 320)
}
