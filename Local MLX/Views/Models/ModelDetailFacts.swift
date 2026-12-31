import SwiftUI

/// The repository's figures, then what only some readers need, folded away.
struct ModelDetailFacts: View {
    @Environment(\.locale) private var locale
    @State private var showsTechnicalDetails = false

    let model: ModelCatalogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            facts
            disclosure {
                DisclosureGroup("Technical Details", isExpanded: $showsTechnicalDetails) {
                    technicalDetails
                }
            }
            disclosure {
                DisclosureGroup("Download files (\(model.downloadFiles.count))") {
                    files
                }
            }
            Text("Repository checks verify config.json, tokenizer, and safetensors weights. They cannot promise that MLX will load this model cleanly until loading runs on this device.")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var facts: some View {
        ModelDetailCard(title: "Details") {
            VStack(alignment: .leading, spacing: 0) {
                if let size = model.estimatedSizeBytes, size > 0 {
                    ModelDetailRow(label: "Size", value: formattedBytes(size, style: .file))
                }
                ModelDetailRow(
                    label: "Model type",
                    value: localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale)
                )
                if let parameters = model.parameterCount {
                    ModelDetailRow(label: "Parameters", value: ModelCenterCatalogPolicy.formattedParameterCount(parameters))
                }
                if let quantization = model.quantizationLabel {
                    ModelDetailRow(label: "Quantization", value: quantization)
                }
                if let context = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
                    ModelDetailRow(label: "Estimated usable context", value: "\(context.formatted()) tokens")
                }
                if let maximum = model.maximumContextTokens {
                    ModelDetailRow(label: "Model max context", value: "\(maximum.formatted()) tokens")
                }
                if let license = model.license {
                    ModelDetailRow(label: "License", value: license)
                }
                if let downloads = model.downloads {
                    ModelDetailRow(label: "Downloads", value: compact(downloads))
                }
                if let likes = model.likes {
                    ModelDetailRow(label: "Likes", value: compact(likes))
                }
                if let updated = model.lastModified {
                    ModelDetailRow(label: "Updated", value: updated.formatted(.relative(presentation: .named).locale(locale)))
                }
            }
        }
    }

    private func compact(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).locale(locale))
    }

    private var technicalDetails: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let architecture = model.architecture {
                ModelDetailRow(label: "Architecture", value: architecture)
            }
            ModelDetailRow(label: "Formats", value: ModelCenterCatalogPolicy.fileFormatSummary(for: model.downloadFiles))
            if let mixture = model.mixtureOfExperts {
                ModelDetailRow(label: "Experts", value: expertSummary(mixture))
            }
            if let tokensPerSecond = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
                let formatted = tokensPerSecond.formatted(.number.precision(.fractionLength(0)).locale(locale))
                ModelDetailRow(
                    label: "Estimated decode ceiling",
                    value: "~\(formatted) tok/s (\(AppleSiliconHardwareProfile.current.chipName))"
                )
            }
            if !model.languages.isEmpty {
                ModelDetailRow(label: "Languages", value: model.languages.joined(separator: ", "))
            }
            if !model.baseModels.isEmpty {
                ModelDetailRow(label: "Base models", value: baseModelNames)
            }
            ModelDetailRow(label: "Revision", value: model.revision)
            if model.mixtureOfExperts != nil {
                Text("Mixture of experts: only some experts compute each token, but every weight still loads into memory.")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .padding(.top, LocalMLXTheme.Spacing.sm)
            }
        }
        .fontWeight(.regular)
    }

    /// Hub tags prefix the relation ("finetune:owner/name"); only the repository matters here.
    private var baseModelNames: String {
        let names = model.baseModels.compactMap { $0.split(separator: ":").last.map(String.init) }
        return Set(names).sorted().joined(separator: ", ")
    }

    private func expertSummary(_ mixture: MixtureOfExperts) -> String {
        let total = mixture.experts.formatted(.number.locale(locale))
        guard let active = mixture.activePerToken?.formatted(.number.locale(locale)) else { return total }
        return localizedString("\(active) of \(total) active", locale: locale)
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            ForEach(model.downloadFiles, id: \.self) { file in
                HStack(alignment: .firstTextBaseline, spacing: LocalMLXTheme.Spacing.md) {
                    Text(file)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer(minLength: LocalMLXTheme.Spacing.sm)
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
        .padding(.top, LocalMLXTheme.Spacing.sm)
    }

    private func disclosure(@ViewBuilder content: () -> some View) -> some View {
        content()
            .font(.subheadline.weight(.medium))
            .padding(LocalMLXTheme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.control)
    }
}

/// A card of the model detail, with an optional heading.
struct ModelDetailCard<Content: View>: View {
    var title: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            if let title {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
    }
}

/// A label and its value on one line, or stacked when they do not fit.
private struct ModelDetailRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: LocalMLXTheme.Spacing.md) {
                Text(label)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Spacer(minLength: LocalMLXTheme.Spacing.sm)
                Text(verbatim: value)
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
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
        .padding(.vertical, LocalMLXTheme.Spacing.sm)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
