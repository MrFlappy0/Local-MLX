import SwiftUI

/// What the avatar is doing. It changes the eyes and the pace of the idle motion.
enum AvatarMood: Equatable {
    case idle, thinking, sleeping, speaking, listening
}

/// Local MLX's avatar: a small on-device companion with a glass visor.
///
/// The same drawing is the app icon (`tools/generate-app-icon.sh` renders this file) and the
/// Dynamic Island mascot, so it depends on SwiftUI only.
struct LocalMLXAvatar: View {
    var size: CGFloat = 96
    var mood: AvatarMood = .idle
    var isAnimated = false
    /// Where it looks, from -1 to 1 on both axes; zero is straight ahead.
    var gaze = CGSize.zero
    /// Loudness from 0 to 1 while listening or speaking; nil moves the mouth on its own.
    var level: Double?
    /// How full of energy it is, from 0 to 1; nil is full.
    var charge: Double?
    /// The look to draw; nil draws the one the person saved.
    var style: AvatarStyle?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AvatarStyle.storageKey, store: AvatarStyle.defaults) private var savedStyle: Data?

    var body: some View {
        let look = style ?? AvatarStyle(data: savedStyle)
        Group {
            if isAnimated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let time = context.date.timeIntervalSinceReferenceDate
                    figure(look, Pose(
                        lift: sin(time * (mood == .thinking ? 4 : 1.6)) * size * 0.022,
                        openness: time.truncatingRemainder(dividingBy: 4.2) < 0.14 ? 0.12 : 1,
                        sway: mood == .thinking ? sin(time * 2.4) * size * 0.05 : 0,
                        mouthOpening: mood == .speaking ? loudness ?? abs(sin(time * 9) * sin(time * 3.7)) : 0
                    ))
                }
            } else {
                figure(look, Pose(mouthOpening: mood == .speaking ? loudness ?? 0 : 0))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private struct Pose {
        var lift: CGFloat = 0
        var openness: CGFloat = 1
        var sway: CGFloat = 0
        var mouthOpening: CGFloat = 0
    }

    private var loudness: CGFloat? {
        level.map { $0.isFinite ? CGFloat(min(max($0, 0), 1)) : 0 }
    }

    /// The antenna and ears swell with the voice while it listens.
    private var pulse: CGFloat {
        mood == .listening && !reduceMotion ? 1 + (loudness ?? 0) * 0.45 : 1
    }

    private func figure(_ look: AvatarStyle, _ pose: Pose) -> some View {
        ZStack {
            antenna(look).offset(y: -size * 0.40)
            if look.ears == .cat {
                HStack(spacing: size * 0.30) {
                    catEar(look, leaning: -14)
                    catEar(look, leaning: 14)
                }
                .offset(y: -size * 0.29)
            } else if look.ears != .none {
                HStack(spacing: size * 0.70) {
                    ear(look)
                    ear(look)
                }
                .offset(y: size * 0.04)
            }
            head(look).offset(y: size * 0.05)
            visor(look, pose)
                .animation(.smooth(duration: 0.25)) {
                    $0.offset(x: gaze.width * size * 0.03, y: size * 0.07 + gaze.height * size * 0.02)
                }
            accessory(look)
        }
        .frame(width: size, height: size)
        // The head leans a little toward what it watches; the face moves more than the head.
        .animation(.smooth(duration: 0.25)) {
            $0.rotationEffect(.degrees(gaze.width * 7), anchor: .bottom)
                .offset(x: gaze.width * size * 0.03, y: gaze.height * size * 0.025)
        }
        .offset(y: pose.lift)
    }

    private func bodyGradient(_ look: AvatarStyle) -> LinearGradient {
        LinearGradient(colors: [look.top.color, look.bottom.color], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func headShape(_ look: AvatarStyle) -> AnyShape {
        switch look.head {
        case .soft: AnyShape(RoundedRectangle(cornerRadius: size * 0.30, style: .continuous))
        case .round: AnyShape(Ellipse())
        case .square: AnyShape(RoundedRectangle(cornerRadius: size * 0.13, style: .continuous))
        }
    }

    private func head(_ look: AvatarStyle) -> some View {
        let shape = headShape(look)
        return ZStack {
            if let charge {
                // Empty, then filled from the bottom as the energy arrives.
                shape.fill(Color.gray.opacity(0.45))
                shape.fill(bodyGradient(look))
                    .mask {
                        Rectangle()
                            .scaleEffect(y: min(max(charge, 0), 1), anchor: .bottom)
                    }
                    .animation(.smooth(duration: 0.6), value: charge)
            } else {
                shape.fill(bodyGradient(look))
            }
        }
        .overlay {
            shape.fill(LinearGradient(colors: [.white.opacity(0.38), .clear], startPoint: .top, endPoint: .center))
        }
        .overlay { shape.stroke(.white.opacity(0.35), lineWidth: max(size * 0.012, 0.5)) }
        .frame(width: size * 0.78, height: size * 0.70)
    }

    private func ear(_ look: AvatarStyle) -> some View {
        Capsule()
            .fill(bodyGradient(look))
            .frame(width: size * (look.ears == .round ? 0.19 : 0.13), height: size * (look.ears == .round ? 0.19 : 0.26))
            .scaleEffect(pulse)
    }

    private func catEar(_ look: AvatarStyle, leaning degrees: Double) -> some View {
        AvatarTriangle()
            .fill(bodyGradient(look))
            .frame(width: size * 0.22, height: size * 0.20)
            .rotationEffect(.degrees(degrees))
            .scaleEffect(pulse, anchor: .bottom)
    }

    @ViewBuilder
    private func antenna(_ look: AvatarStyle) -> some View {
        switch look.antenna {
        case .single:
            stem(look)
        case .double:
            HStack(spacing: size * 0.14) {
                stem(look).rotationEffect(.degrees(-16), anchor: .bottom)
                stem(look).rotationEffect(.degrees(16), anchor: .bottom)
            }
        case .bolt:
            Image(systemName: "bolt.fill")
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.14, height: size * 0.20)
                .foregroundStyle(look.glow.color)
                .shadow(color: look.glow.color.opacity(0.8), radius: size * 0.05)
                .scaleEffect(pulse)
        case .none:
            EmptyView()
        }
    }

    private func stem(_ look: AvatarStyle) -> some View {
        VStack(spacing: -size * 0.01) {
            Circle()
                .fill(look.glow.color)
                .frame(width: size * 0.12, height: size * 0.12)
                .shadow(color: look.glow.color.opacity(0.8), radius: size * 0.05 * pulse)
                .scaleEffect(pulse)
            Capsule()
                .fill(bodyGradient(look))
                .frame(width: size * 0.045, height: size * 0.10)
        }
    }

    private func visor(_ look: AvatarStyle, _ pose: Pose) -> some View {
        RoundedRectangle(cornerRadius: size * (look.head == .square ? 0.09 : 0.17), style: .continuous)
            .fill(look.visor.color)
            .frame(width: size * 0.60, height: size * 0.38)
            .overlay {
                VStack(spacing: size * 0.055) {
                    HStack(spacing: size * 0.15) {
                        eye(look, openness: pose.openness)
                        eye(look, openness: pose.openness)
                    }
                    mouth(look, opening: pose.mouthOpening)
                }
                .offset(x: pose.sway + gaze.width * size * 0.07, y: gaze.height * size * 0.05)
            }
    }

    private func eye(_ look: AvatarStyle, openness: CGFloat) -> some View {
        let shut = mood == .sleeping ? 0.15 : openness
        let height = max(size * 0.13 * shut, size * 0.018)
        return Group {
            switch look.eyes {
            case .pill:
                Capsule().fill(look.glow.color)
                    .frame(width: size * 0.085, height: height)
            case .round:
                Ellipse().fill(look.glow.color)
                    .frame(width: size * 0.11, height: max(size * 0.11 * shut, size * 0.018))
            case .square:
                RoundedRectangle(cornerRadius: size * 0.022, style: .continuous).fill(look.glow.color)
                    .frame(width: size * 0.095, height: max(size * 0.10 * shut, size * 0.018))
            case .happy:
                AvatarArc()
                    .stroke(look.glow.color, style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round))
                    .frame(width: size * 0.10, height: size * 0.06 * shut)
                    .rotationEffect(.degrees(180))
            }
        }
        .frame(width: size * 0.12, height: size * 0.13)
        .shadow(color: look.glow.color.opacity(0.7), radius: size * 0.03)
        .animation(.smooth(duration: 0.3), value: mood)
    }

    @ViewBuilder
    private func mouth(_ look: AvatarStyle, opening: CGFloat) -> some View {
        let color = look.glow.color.opacity(0.85)
        // The face keeps its layout while the mouth moves.
        Group {
            if look.mouth == .none && mood != .speaking {
                Color.clear
            } else if look.mouth == .smile && opening == 0 && mood != .thinking {
                AvatarArc()
                    .stroke(color, style: StrokeStyle(lineWidth: size * 0.028, lineCap: .round))
                    .frame(width: size * 0.15, height: size * 0.045)
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: size * (mood == .thinking ? 0.06 : 0.14), height: size * (0.032 + opening * 0.05))
            }
        }
        .frame(width: size * 0.16, height: size * 0.032)
    }

    @ViewBuilder
    private func accessory(_ look: AvatarStyle) -> some View {
        switch look.accessory {
        case .none:
            EmptyView()
        case .glasses:
            HStack(spacing: size * 0.04) {
                lens
                lens
            }
            .overlay { Capsule().fill(.white.opacity(0.85)).frame(width: size * 0.06, height: size * 0.016) }
            .offset(x: gaze.width * size * 0.06, y: size * 0.035 + gaze.height * size * 0.04)
        case .headphones:
            ZStack {
                AvatarArc()
                    .stroke(Color(white: 0.16), style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                    .frame(width: size * 0.82, height: size * 0.36)
                    .offset(y: -size * 0.19)
                HStack(spacing: size * 0.68) {
                    cup(look)
                    cup(look)
                }
                .offset(y: size * 0.03)
            }
        case .crown:
            AvatarCrown()
                .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.34, height: size * 0.17)
                .offset(y: -size * 0.33)
        case .bowTie:
            ZStack {
                AvatarBowTie().fill(look.glow.color)
                Circle().fill(look.glow.color).frame(width: size * 0.07)
            }
            .frame(width: size * 0.30, height: size * 0.14)
            .offset(y: size * 0.40)
        }
    }

    private var lens: some View {
        Circle()
            .stroke(.white.opacity(0.85), lineWidth: size * 0.018)
            .frame(width: size * 0.19, height: size * 0.19)
    }

    private func cup(_ look: AvatarStyle) -> some View {
        Capsule()
            .fill(Color(white: 0.16))
            .overlay { Capsule().fill(look.glow.color).padding(size * 0.045) }
            .frame(width: size * 0.15, height: size * 0.28)
            .scaleEffect(pulse)
    }
}

/// The upper half of an ellipse, as a line.
nonisolated private struct AvatarArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.maxY * 1.3 - rect.minY * 0.3),
            control2: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.maxY * 1.3 - rect.minY * 0.3)
        )
        return path
    }
}

nonisolated private struct AvatarTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX * 0.9, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.width * 0.1, y: rect.midY))
        return path
    }
}

nonisolated private struct AvatarCrown: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.2))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.27, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.27, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.2))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

nonisolated private struct AvatarBowTie: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
