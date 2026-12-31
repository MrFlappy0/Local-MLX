import SwiftUI

/// What this device can give a model, on the gauge every model is read against.
struct ModelCatalogBudgetHeader: View {
    /// Off where the screen already draws a memory bar, so two gauges never compete.
    var showsGauge = true

    var body: some View {
        let physical = ProcessInfo.processInfo.physicalMemory
        let budget = ModelCenterCatalogPolicy.planningBudgetBytes(physicalMemoryBytes: physical)

        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            sentence(
                total: formattedBytes(MemoryScale.nominalBytes(Int64(clamping: physical)), style: .memory),
                budget: formattedBytes(budget, style: .memory)
            )
            .font(.caption)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            if showsGauge {
                MemoryGauge(
                    scale: MemoryScale(estimatedBytes: 0, physicalBytes: Int64(clamping: physical), limitBytes: budget),
                    size: .bar
                )
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.xs)
    }

    private func sentence(total: String, budget: String) -> Text {
        #if os(macOS)
        Text("This Mac has \(total). Local MLX plans for up to \(budget) per model.")
        #else
        UIDevice.current.userInterfaceIdiom == .pad
            ? Text("This iPad has \(total). Local MLX plans for up to \(budget) per model.")
            : Text("This iPhone has \(total). Local MLX plans for up to \(budget) per model.")
        #endif
    }
}

#Preview("Model Catalog Budget") {
    ModelCatalogBudgetHeader()
        .padding()
        .frame(width: 340)
}
