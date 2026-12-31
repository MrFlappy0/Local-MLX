import SwiftUI

/// What this model takes, on the whole memory of this device: the large gauge of Discover.
struct ModelDetailMemorySection: View {
    let model: ModelCatalogEntry

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let physical = ProcessInfo.processInfo.physicalMemory
        let budget = ModelCenterCatalogPolicy.planningBudgetBytes(physicalMemoryBytes: physical)
        let estimate = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(
            weightBytes: model.estimatedWeightBytes,
            kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
        )

        ModelDetailCard {
            let heading = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: LocalMLXTheme.Spacing.sm))
            heading {
                title
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let estimate {
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: LocalMLXTheme.Spacing.sm) }
                    Text("about \(formattedBytes(estimate, style: .memory))")
                        .font(.headline)
                        .monospacedDigit()
                }
            }

            if let estimate {
                MemoryGauge(
                    scale: MemoryScale(estimatedBytes: estimate, physicalBytes: Int64(clamping: physical), limitBytes: budget),
                    size: .scale
                )
                .padding(.top, LocalMLXTheme.Spacing.xs)
                HStack {
                    Text(verbatim: "0")
                    Spacer()
                    Text(verbatim: formattedBytes(MemoryScale.nominalBytes(Int64(clamping: physical)), style: .memory))
                }
                .font(LocalMLXTheme.Typography.readout)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .accessibilityHidden(true)
            }

            FitVerdictLabel(
                weightBytes: model.estimatedWeightBytes,
                kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
            )
            .font(.subheadline.weight(.semibold))

            minimumMemory

            if estimate != nil {
                Text("An estimate until the model has run here. The mark is the \(formattedBytes(budget, style: .memory)) Local MLX plans for per model.")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var title: Text {
        #if os(macOS)
        Text("Memory on this Mac")
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? Text("Memory on this iPad") : Text("Memory on this iPhone")
        #endif
    }

    /// Next to the warning, so the reader learns at once which Mac would be large enough.
    @ViewBuilder
    private var minimumMemory: some View {
        if ModelCenterCatalogPolicy.memoryFit(
            weightBytes: model.estimatedWeightBytes,
            kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        ) == .mayExceed,
            let gigabytes = ModelCenterCatalogPolicy.minimumMacMemoryGigabytes(
                weightBytes: model.estimatedWeightBytes,
                kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken
            ) {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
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
}
