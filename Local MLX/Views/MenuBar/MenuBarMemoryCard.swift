#if os(macOS)
import SwiftUI

/// The device memory gauge of the menu bar window, with the way to free it.
struct MenuBarMemoryCard: View {
    let reading: MemoryReading
    let canUnload: Bool
    let isUnloadDisabled: Bool
    let onUnload: () -> Void

    /// False when there is nothing to measure: Apple Intelligence, or no reading yet.
    static func hasMeasure(_ reading: MemoryReading) -> Bool {
        reading.phase != .unavailable && reading.phase != .systemManaged
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            if Self.hasMeasure(reading) {
                measure
            }
            if canUnload {
                Button("Unload Model", systemImage: "eject", action: onUnload)
                    .controlSize(.small)
                    .disabled(isUnloadDisabled)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .font(LocalMLXTheme.Typography.metadata)
        .padding(LocalMLXTheme.Spacing.md)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
    }

    private var measure: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("Device Memory")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Spacer()
                Text(verbatim: reading.summary)
                    .font(LocalMLXTheme.Typography.readout)
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
            }
            MemoryGauge(scale: MemoryScale(reading))
            if reading.phase == .overLimit {
                Label("Above the GPU limit. Replies may be slower.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(LocalMLXTheme.dangerTint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Device Memory")
        .accessibilityValue(Text(verbatim: spokenValue))
    }

    private var spokenValue: String {
        guard reading.phase == .overLimit else { return reading.accessibilitySummary }
        return reading.accessibilitySummary + ". "
            + localizedString("Above the GPU limit. Replies may be slower.")
    }
}

#Preview("Memory") {
    VStack(spacing: LocalMLXTheme.Spacing.md) {
        ForEach([MemoryReading.Phase.loaded, .overLimit, .noModel], id: \.self) { phase in
            MenuBarMemoryCard(
                reading: .sample(phase),
                canUnload: phase != .noModel,
                isUnloadDisabled: false,
                onUnload: {}
            )
        }
    }
    .padding(LocalMLXTheme.Spacing.md)
    .frame(width: 350)
}
#endif
