import SwiftUI

/// The second instrument: how full the open chat's context is. The bar measures the device's
/// memory, the ring measures the conversation. They are never swapped.
struct ContextRing: View {
    let usage: ContextUsage?
    var size: CGFloat = 16

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let lineWidth = max(size * 0.17, 2)
        ZStack {
            Circle()
                .strokeBorder(LocalMLXTheme.GaugeColor.track, lineWidth: lineWidth)
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: usage.map { max($0.fraction, 0.02) } ?? 0)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .animation(
            LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.gauge, reduceMotion: reduceMotion),
            value: usage
        )
        .accessibilityHidden(true)
    }

    private var tint: Color {
        usage?.isNearlyFull == true ? LocalMLXTheme.warningTint : LocalMLXTheme.accent
    }
}

#Preview {
    HStack(spacing: 16) {
        ContextRing(usage: nil)
        ContextRing(usage: ContextUsage(tokens: 3_120, window: 8_192, maxOutputTokens: 1_024))
        ContextRing(usage: ContextUsage(tokens: 7_100, window: 8_192, maxOutputTokens: 1_024))
        ContextRing(usage: ContextUsage(tokens: 3_120, window: 8_192, maxOutputTokens: 1_024), size: 32)
    }
    .padding()
}
