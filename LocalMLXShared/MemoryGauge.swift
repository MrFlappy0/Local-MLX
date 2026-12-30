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

    /// Fills. No bounce: a measure never overshoots its value.
    nonisolated static let animation: Animation = .spring(duration: 0.5, bounce: 0)

    let scale: MemoryScale
    var size = Size.bar
    /// For tinted and vibrant widgets, where the system keeps only the opacity of a colour.
    var isMonochrome = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(trackColor)

                HStack(spacing: 0) {
                    Rectangle()
                        .fill(weightsColor)
                        .frame(width: segment(scale.weights, of: width))
                    // Hatched, so the two parts differ without their colour.
                    HatchedSegment(lineSpacing: size == .line ? 3 : 4, fill: workingColor)
                        .frame(width: segment(scale.working, of: width))
                }
                .clipShape(Capsule())

                if scale.estimate > 0 {
                    Capsule()
                        .fill(estimateColor.opacity(0.16))
                        .strokeBorder(estimateColor, lineWidth: size == .line ? 1 : 1.5)
                        .frame(width: segment(scale.estimate, of: width))
                }

                Capsule().strokeBorder(outlineColor, lineWidth: size == .line ? 0.5 : 1)
            }
            .frame(height: size.height)
            // Over the bar rather than in it: the tick is taller and must not stretch it.
            .overlay(alignment: .leading) {
                if let limit = scale.limit {
                    Capsule()
                        .fill(tickColor)
                        .frame(width: 1.5, height: size.height + (size == .line ? 4 : 8))
                        .offset(x: width * limit - 0.75)
                }
            }
            .animation(reduceMotion ? nil : Self.animation, value: scale)
        }
        .frame(height: size.height)
        // The text beside a gauge carries its value.
        .accessibilityHidden(true)
    }

    private var accentColor: Color { isMonochrome ? .primary : GaugePalette.accent.color }
    private var dangerColor: Color { isMonochrome ? .primary : GaugePalette.critical.color }
    private var trackColor: Color { isMonochrome ? .primary.opacity(0.2) : GaugePalette.gaugeTrack.color }
    private var workingColor: Color { isMonochrome ? .primary.opacity(0.55) : GaugePalette.gaugeWorking.color }
    private var outlineColor: Color { isMonochrome ? .primary.opacity(0.4) : GaugePalette.gaugeOutline.color }
    private var tickColor: Color { isMonochrome ? .primary : GaugePalette.ink.color }
    private var weightsColor: Color { scale.isOverLimit ? dangerColor : accentColor }
    private var estimateColor: Color { weightsColor }

    /// Anything measured stays visible, however small.
    private func segment(_ share: Double, of width: CGFloat) -> CGFloat {
        share > 0 ? max(width * share, 2) : 0
    }
}

/// Diagonal lines over the lighter gauge blue.
struct HatchedSegment: View {
    var lineSpacing: CGFloat = 4
    var fill = GaugePalette.gaugeWorking.color

    var body: some View {
        fill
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
    let scale = { (weights: Int64, working: Int64) in
        MemoryScale(
            weightsBytes: weights * gigabyte,
            workingBytes: working * gigabyte,
            limitBytes: 12 * gigabyte,
            physicalBytes: 16 * gigabyte,
            isOverLimit: weights + working > 12
        )
    }
    VStack(spacing: 24) {
        MemoryGauge(scale: scale(5, 1), size: .line)
        MemoryGauge(scale: scale(5, 1))
        MemoryGauge(scale: scale(5, 1), size: .scale)
        MemoryGauge(scale: scale(0, 0))
        MemoryGauge(scale: scale(12, 1))
        MemoryGauge(scale: MemoryScale(
            estimatedBytes: 6 * gigabyte, physicalBytes: 16 * gigabyte, limitBytes: 12 * gigabyte
        ), size: .scale)
        MemoryGauge(scale: scale(5, 1)).environment(\.layoutDirection, .rightToLeft)
        MemoryGauge(scale: scale(5, 1), isMonochrome: true)
    }
    .padding(24)
    .frame(width: 320)
    .background(GaugePalette.sidebar.color)
}
