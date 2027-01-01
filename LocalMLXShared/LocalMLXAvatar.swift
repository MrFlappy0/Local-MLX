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
    var pulse: CGFloat {
        mood == .listening && !reduceMotion ? 1 + (loudness ?? 0) * 0.45 : 1
    }

    private func figure(_ look: AvatarStyle, _ pose: Pose) -> some View {
        ZStack {
            antenna(look).offset(y: -size * 0.40)
            ears(look)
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

    func bodyGradient(_ look: AvatarStyle) -> LinearGradient {
        LinearGradient(colors: [look.top.color, look.bottom.color], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func headShape(_ look: AvatarStyle) -> AnyShape {
        switch look.head {
        case .soft: AnyShape(RoundedRectangle(cornerRadius: size * 0.30, style: .continuous))
        case .round: AnyShape(Ellipse())
        case .square: AnyShape(RoundedRectangle(cornerRadius: size * 0.13, style: .continuous))
        case .dome: AnyShape(UnevenRoundedRectangle(
            topLeadingRadius: size * 0.39,
            bottomLeadingRadius: size * 0.14,
            bottomTrailingRadius: size * 0.14,
            topTrailingRadius: size * 0.39
        ))
        case .hexagon: AnyShape(AvatarHexagon())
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

    private func visor(_ look: AvatarStyle, _ pose: Pose) -> some View {
        RoundedRectangle(cornerRadius: size * (look.head == .square ? 0.09 : 0.17), style: .continuous)
            .fill(look.visor.color)
            .frame(width: size * 0.60, height: size * 0.38)
            .overlay {
                ZStack {
                    cheeks(look).offset(y: size * 0.035)
                    VStack(spacing: size * 0.055) {
                        HStack(spacing: size * 0.15) {
                            eye(look, openness: pose.openness, isTrailing: false)
                            eye(look, openness: pose.openness, isTrailing: true)
                        }
                        mouth(look, opening: pose.mouthOpening)
                    }
                }
                .offset(x: pose.sway + gaze.width * size * 0.07, y: gaze.height * size * 0.05)
            }
    }
}
