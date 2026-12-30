import SwiftUI

/// The composer's instrument: the context ring with its count. iPhone, where the sidebar is out of
/// sight, also gets the device's memory. Opens the same panel as the sidebar footer.
struct ContextMeterButton: View {
    let viewModel: LocalChatViewModel
    let settings: GenerationSettings
    let onOpenRuntimeSettings: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isPanelPresented = false

    /// True when there is something to measure. Lets the composer leave out an empty strip.
    static func isNeeded(viewModel: LocalChatViewModel) -> Bool {
        viewModel.loadedModelID != nil && (viewModel.contextTokenCount != nil || !viewModel.isAppleModelLoaded)
    }

    var body: some View {
        if Self.isNeeded(viewModel: viewModel) {
            Button {
                isPanelPresented = true
            } label: {
                ContextMeterLabel(
                    usage: viewModel.contextUsage(for: settings),
                    reading: viewModel.memoryReading,
                    isCompact: horizontalSizeClass == .compact
                )
            }
            .buttonStyle(.gaugeChip)
            .liveMemory(of: viewModel)
            .modelMemoryPopover(
                isPresented: $isPanelPresented,
                viewModel: viewModel,
                settings: settings,
                onOpenRuntimeSettings: onOpenRuntimeSettings
            )
            .help("Shows the memory and context used by the model.")
            .accessibilityHint("Shows the memory and context used by the model.")
        }
    }
}

struct ContextMeterLabel: View {
    let usage: ContextUsage?
    let reading: MemoryReading
    let isCompact: Bool

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            if isCompact, reading.usedBytes > 0 {
                MemoryGauge(scale: MemoryScale(reading), size: .line)
                    .frame(width: 36)
                Text(verbatim: reading.usedText)
                    .font(LocalMLXTheme.Typography.readout)
            }
            HStack(spacing: 6) {
                ContextRing(usage: usage, size: 14)
                text
            }
        }
        .foregroundStyle(usage?.isNearlyFull == true ? LocalMLXTheme.warningTint : LocalMLXTheme.Ink.secondary)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Context Window")
        .accessibilityValue(Text(verbatim: accessibilityValue))
    }

    @ViewBuilder
    private var text: some View {
        if let usage {
            Text(verbatim: isCompact
                ? usage.fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale))
                : usage.summary(locale: locale))
                .font(LocalMLXTheme.Typography.readout)
        } else if !isCompact {
            Text("Context Window")
                .font(LocalMLXTheme.Typography.metadata)
        }
    }

    private var accessibilityValue: String {
        [usage?.summary(locale: locale), reading.accessibilitySummary].compactMap(\.self).joined(separator: ", ")
    }
}

#Preview {
    let usage = ContextUsage(tokens: 3_120, window: 8_192, maxOutputTokens: 1_024)
    VStack(alignment: .leading, spacing: 16) {
        ContextMeterLabel(usage: usage, reading: .sample(.loaded), isCompact: false)
        ContextMeterLabel(usage: nil, reading: .sample(.loaded), isCompact: false)
        ContextMeterLabel(usage: usage, reading: .sample(.loaded), isCompact: true)
        ContextMeterLabel(
            usage: ContextUsage(tokens: 7_100, window: 8_192, maxOutputTokens: 1_024),
            reading: .sample(.loaded),
            isCompact: false
        )
    }
    .padding()
}
