import SwiftUI

/// Home of an empty conversation before any model is chosen, with the shortest way to get one.
struct ChatModelChoiceCard: View {
    let appleAvailability: AppleModelAvailability
    let installedModels: [LocalModel]
    let recommendations: [RecommendedModel]
    let isHighlighted: Bool
    let onSelectModel: (LocalModel) -> Void
    let onBrowseModels: () -> Void

    /// The device before anything is loaded: its size and its GPU limit.
    private let reading = MemoryReading(
        snapshot: MLXMemorySnapshot(
            activeBytes: 0, cacheBytes: 0, peakBytes: 0,
            recommendedMaxBytes: MLXDeviceGate.maxRecommendedWorkingSetBytes(), modelBytes: nil
        ),
        isModelLoaded: false
    )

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
        VStack(spacing: LocalMLXTheme.Spacing.xl) {
            VStack(spacing: LocalMLXTheme.Spacing.sm) {
                PointerFollowingAvatar(size: 56)
                    .padding(.bottom, LocalMLXTheme.Spacing.sm)
                Text("Choose a model")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if isHighlighted {
                    Label("Choose a model to send your message.", systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(LocalMLXTheme.warningTint)
                } else {
                    Text("Models run on this device. Your message stays in the composer.")
                        .font(.subheadline)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            deviceMemory

            VStack(spacing: LocalMLXTheme.Spacing.md) {
                options
            }
        }
        .frame(maxWidth: 380)
    }

    private var deviceMemory: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Device Memory")
                    .font(LocalMLXTheme.Typography.sectionLabel)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Text(verbatim: reading.physicalText)
                    .font(.title.weight(.semibold).monospacedDigit())
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
            }
            .accessibilityElement(children: .combine)
            MemoryGauge(scale: MemoryScale(reading), size: .scale)
                .padding(.vertical, LocalMLXTheme.Spacing.xs)
            MemoryLegend(reading: reading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var options: some View {
        if appleAvailability == .available {
            primaryButton("Use Apple Intelligence", systemImage: "apple.logo") {
                onSelectModel(.appleIntelligence)
            }
            Text("Built in, nothing to download")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            installedMenu
            Button("Browse Models", action: onBrowseModels)
                .buttonStyle(.borderless)
                .foregroundStyle(LocalMLXTheme.accent)
                .localMLXTouchTarget()
        } else {
            if installedModels.isEmpty {
                recommendationList
            } else {
                installedMenu
            }
            primaryButton("Browse Models", systemImage: "square.and.arrow.down", action: onBrowseModels)
            // Only reasons the user can act on or wait out.
            if appleAvailability == .intelligenceNotEnabled || appleAvailability == .modelNotReady,
               let reason = appleAvailability.reason {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func primaryButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity)
        }
        .localMLXProminentButton()
        .buttonBorderShape(.capsule)
        .controlSize(.large)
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
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            ForEach(recommendations) { recommendation in
                Button(action: onBrowseModels) {
                    recommendationRow(recommendation)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the model catalog.")
            }
        }
    }

    private func recommendationRow(_ recommendation: RecommendedModel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                ModelFamilyIcon(repositoryID: recommendation.id, size: 20)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(recommendation.name)
                        .font(.subheadline)
                        .foregroundStyle(LocalMLXTheme.Ink.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(recommendation.useCase.title)
                        .font(.caption)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
                Spacer(minLength: 8)
                Text("\(recommendation.approximateGigabytes.formatted(.number.precision(.fractionLength(0...1)))) GB")
                    .font(LocalMLXTheme.Typography.readout)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            // The app counts loaded weights as 1.2 times their size on disk (ModelLoadingGuardrail).
            MemoryGauge(
                scale: MemoryScale(
                    estimatedBytes: Int64(recommendation.approximateGigabytes * 1_000_000_000 * 1.2),
                    physicalBytes: reading.physicalBytes,
                    limitBytes: reading.limitBytes
                ),
                size: .line
            )
        }
        .padding(.vertical, LocalMLXTheme.Spacing.xs)
        .localMLXTouchTarget()
        .contentShape(.rect)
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
