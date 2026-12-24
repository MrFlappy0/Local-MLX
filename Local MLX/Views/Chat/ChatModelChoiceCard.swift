import SwiftUI

/// Home of an empty conversation before any model is chosen, with the shortest way to get one.
struct ChatModelChoiceCard: View {
    let appleAvailability: AppleModelAvailability
    let installedModels: [LocalModel]
    let recommendations: [RecommendedModel]
    let isHighlighted: Bool
    let onSelectModel: (LocalModel) -> Void
    let onBrowseModels: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            paddedCard
                .frame(maxHeight: .infinity)
            ScrollView {
                paddedCard
            }
        }
    }

    private var paddedCard: some View {
        card
            .padding(.horizontal, 16)
            .padding(.vertical, LocalMLXTheme.Spacing.lg)
            .frame(maxWidth: .infinity)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose a model")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if isHighlighted {
                    Label("Choose a model to send your message.", systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                } else {
                    Text("Models run on this device. Your message stays in the composer.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            options
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.medium)
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
                    .strokeBorder(.orange, lineWidth: 1.5)
            }
        }
        .frame(maxWidth: 440)
    }

    @ViewBuilder
    private var options: some View {
        if appleAvailability == .available {
            Button("Use Apple Intelligence", systemImage: "apple.logo") {
                onSelectModel(.appleIntelligence)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("Built in, nothing to download")
                .font(.caption)
                .foregroundStyle(.secondary)
            installedMenu
            Button("Browse Models", action: onBrowseModels)
                .buttonStyle(.bordered)
        } else {
            if installedModels.isEmpty {
                recommendationList
            } else {
                installedMenu
            }
            Button("Browse Models", systemImage: "square.and.arrow.down", action: onBrowseModels)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            // Only reasons the user can act on or wait out.
            if appleAvailability == .intelligenceNotEnabled || appleAvailability == .modelNotReady,
               let reason = appleAvailability.reason {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var installedMenu: some View {
        if !installedModels.isEmpty {
            Menu("Installed Models") {
                ForEach(installedModels) { model in
                    Button(model.name) { onSelectModel(model) }
                }
            }
            .fixedSize()
        }
    }

    private var recommendationList: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            Text("Recommended for this device")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(recommendations) { recommendation in
                Button(action: onBrowseModels) {
                    HStack(spacing: LocalMLXTheme.Spacing.sm) {
                        ModelFamilyIcon(repositoryID: recommendation.id, size: 20)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(recommendation.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(recommendation.useCase.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text("\(recommendation.approximateGigabytes.formatted(.number.precision(.fractionLength(0...1)))) GB")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the model catalog.")
            }
        }
    }
}

#Preview("Apple Model Available") {
    ChatModelChoiceCard(
        appleAvailability: .available,
        installedModels: [],
        recommendations: [],
        isHighlighted: false,
        onSelectModel: { _ in },
        onBrowseModels: {}
    )
    .frame(width: 520, height: 420)
}

#Preview("Recommendations") {
    ChatModelChoiceCard(
        appleAvailability: .deviceNotEligible,
        installedModels: [],
        recommendations: DeviceModelRecommendations.models(physicalMemoryBytes: 8 * 1_073_741_824, platform: .iOS),
        isHighlighted: true,
        onSelectModel: { _ in },
        onBrowseModels: {}
    )
    .frame(width: 375, height: 520)
}
