import SwiftUI

/// The signature of the app: what a model takes, on a scale from nothing to the whole memory of
/// this device. The scale never changes with its content, so two gauges can always be compared.
struct MemoryGauge: View {
    enum Size {
        /// List rows and the loading line.
        case line
        /// Sidebar, panels and cards.
        case bar
        /// The one large gauge of a screen.
        case scale

        var height: CGFloat {
            switch self {
            case .line: 4
            case .bar: 8
            case .scale: 22
            }
        }
    }

    let scale: MemoryScale
    var size = Size.bar

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(LocalMLXTheme.GaugeColor.track)

                HStack(spacing: 0) {
                    Rectangle()
                        .fill(scale.isOverLimit ? LocalMLXTheme.dangerTint : LocalMLXTheme.GaugeColor.weights)
                        .frame(width: segment(scale.weights, of: width))
                    // Hatched, so the two parts differ without their colour.
                    HatchedSegment(lineSpacing: size == .line ? 3 : 4)
                        .frame(width: segment(scale.working, of: width))
                }
                .clipShape(Capsule())

                if scale.estimate > 0 {
                    Capsule()
                        .fill(estimateColor.opacity(0.16))
                        .strokeBorder(estimateColor, lineWidth: size == .line ? 1 : 1.5)
                        .frame(width: segment(scale.estimate, of: width))
                }

                Capsule().strokeBorder(LocalMLXTheme.GaugeColor.outline, lineWidth: size == .line ? 0.5 : 1)
            }
            .frame(height: size.height)
            // Over the bar rather than in it: the tick is taller and must not stretch it.
            .overlay(alignment: .leading) {
                if let limit = scale.limit {
                    Capsule()
                        .fill(LocalMLXTheme.Ink.primary)
                        .frame(width: 1.5, height: size.height + (size == .line ? 4 : 8))
                        .offset(x: width * limit - 0.75)
                }
            }
            .animation(
                LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.gauge, reduceMotion: reduceMotion),
                value: scale
            )
        }
        .frame(height: size.height)
        // The text beside a gauge carries its value.
        .accessibilityHidden(true)
    }

    private var estimateColor: Color {
        scale.isOverLimit ? LocalMLXTheme.dangerTint : LocalMLXTheme.accent
    }

    /// Anything measured stays visible, however small.
    private func segment(_ share: Double, of width: CGFloat) -> CGFloat {
        share > 0 ? max(width * share, 2) : 0
    }
}

/// Diagonal lines over the lighter gauge blue.
struct HatchedSegment: View {
    var lineSpacing: CGFloat = 4

    var body: some View {
        LocalMLXTheme.GaugeColor.working
            .overlay {
                HatchLines(spacing: lineSpacing)
                    .stroke(.white.opacity(0.55), lineWidth: 1)
            }
            .clipped()
    }
}

nonisolated private struct HatchLines: Shape {
    let spacing: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            var x = rect.minX - rect.height
            while x < rect.maxX {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                x += spacing
            }
        }
    }
}

#Preview("Memory Gauge") {
    let gigabyte: Int64 = 1_073_741_824
    let loaded = MemoryScale(.sample(.loaded))
    VStack(spacing: 24) {
        MemoryGauge(scale: loaded, size: .line)
        MemoryGauge(scale: loaded)
        MemoryGauge(scale: loaded, size: .scale)
        MemoryGauge(scale: MemoryScale(.sample(.noModel)))
        MemoryGauge(scale: MemoryScale(.sample(.overLimit)))
        MemoryGauge(scale: MemoryScale(
            estimatedBytes: 6 * gigabyte, physicalBytes: 16 * gigabyte, limitBytes: 12 * gigabyte
        ), size: .scale)
        MemoryGauge(scale: loaded).environment(\.layoutDirection, .rightToLeft)
    }
    .padding(24)
    .frame(width: 320)
    .background(LocalMLXTheme.Surface.sidebar)
}
