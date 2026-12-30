import SwiftUI

/// Names the parts of a memory gauge, with the same marks as the gauge itself.
struct MemoryLegend: View {
    let reading: MemoryReading

    var body: some View {
        LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.md, lineSpacing: 6) {
            if reading.weightsBytes > 0 {
                entry("Weights", bytes: reading.weightsBytes) {
                    reading.phase == .overLimit ? LocalMLXTheme.dangerTint : LocalMLXTheme.GaugeColor.weights
                }
            }
            if reading.workingBytes > 0 {
                entry("Working Memory", bytes: reading.workingBytes) { HatchedSegment(lineSpacing: 3) }
            }
            if let limit = reading.limitBytes {
                HStack(spacing: 5) {
                    Capsule()
                        .fill(LocalMLXTheme.Ink.primary)
                        .frame(width: 1.5, height: 11)
                        .frame(width: 9)
                        .accessibilityHidden(true)
                    label("GPU Limit", bytes: limit)
                }
            }
        }
        .font(LocalMLXTheme.Typography.metadata)
    }

    private func entry(
        _ title: LocalizedStringKey,
        bytes: Int64,
        @ViewBuilder mark: () -> some View
    ) -> some View {
        HStack(spacing: 5) {
            mark()
                .frame(width: 9, height: 9)
                .clipShape(.rect(cornerRadius: 2))
                .accessibilityHidden(true)
            label(title, bytes: bytes)
        }
    }

    private func label(_ title: LocalizedStringKey, bytes: Int64) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            Text(verbatim: formattedBytes(bytes, style: .memory))
                .font(LocalMLXTheme.Typography.readout)
                .foregroundStyle(LocalMLXTheme.Ink.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    MemoryLegend(reading: .sample(.loaded))
        .padding()
        .frame(width: 320)
}
