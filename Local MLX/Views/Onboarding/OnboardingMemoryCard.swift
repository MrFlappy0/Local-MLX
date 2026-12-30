import SwiftUI

/// The device's memory, and the share the suggested model is expected to take.
struct OnboardingMemoryCard: View {
    var model: RecommendedModel?

    private static let reading = MemoryReading(
        snapshot: MLXMemorySnapshot(
            activeBytes: 0, cacheBytes: 0, peakBytes: 0,
            recommendedMaxBytes: MLXDeviceGate.maxRecommendedWorkingSetBytes(), modelBytes: nil
        ),
        isModelLoaded: false
    )

    private var weightBytes: Int64? {
        model.map { Int64($0.approximateGigabytes * 1_000_000_000) }
    }

    private var estimatedBytes: Int64? {
        ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(
            weightBytes: weightBytes,
            kvCacheBytesPerToken: DeviceModelRecommendations.nominalCacheBytesPerToken
        )
    }

    private var scale: MemoryScale {
        guard let estimate = estimatedBytes else { return MemoryScale(Self.reading) }
        return MemoryScale(
            estimatedBytes: estimate,
            physicalBytes: Self.reading.physicalBytes,
            limitBytes: Self.reading.limitBytes
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Device Memory")
                    .font(.subheadline)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Text(verbatim: formattedBytes(Self.reading.nominalPhysicalBytes, style: .memory))
                    .font(.largeTitle.weight(.semibold).monospacedDigit())
            }
            .accessibilityElement(children: .combine)
            MemoryGauge(scale: scale, size: .scale)
            if Self.reading.limitBytes != nil {
                MemoryLegend(reading: Self.reading)
            }
            // The gauge is hidden from VoiceOver, so its outline needs a written value.
            if let estimatedBytes {
                LabeledContent("Estimated RAM", value: formattedBytes(estimatedBytes, style: .memory))
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .accessibilityElement(children: .combine)
            }
            if let model {
                Divider()
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    ModelFamilyIcon(repositoryID: model.id, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: model.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(2)
                            .truncationMode(.middle)
                        Text("About \(model.approximateGigabytes, format: .number.precision(.fractionLength(0...1))) GB")
                            .font(.caption)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        FitVerdictLabel(
                            weightBytes: weightBytes,
                            kvCacheBytesPerToken: DeviceModelRecommendations.nominalCacheBytesPerToken
                        )
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
    }
}

#Preview {
    OnboardingMemoryCard(model: OnboardingGoal.chat.recommendation())
        .padding()
        .frame(width: 420)
}
