import SwiftUI

/// What the avatar is doing. It changes the eyes and the pace of the idle motion.
enum AvatarMood: Equatable {
    case idle, thinking, sleeping, speaking
}

/// Local MLX's avatar: a small on-device companion with a glass visor.
///
/// The same drawing is the app icon (`tools/generate-app-icon.sh` renders this file) and the
/// Dynamic Island mascot,
/// so it depends on SwiftUI only.
struct LocalMLXAvatar: View {
    var size: CGFloat = 96
    var mood: AvatarMood = .idle
    var isAnimated = false
    /// Where it looks, from -1 to 1 on both axes; zero is straight ahead.
    var gaze = CGSize.zero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isAnimated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let time = context.date.timeIntervalSinceReferenceDate
                    figure(
                        lift: sin(time * (mood == .thinking ? 4 : 1.6)) * size * 0.022,
                        openness: time.truncatingRemainder(dividingBy: 4.2) < 0.14 ? 0.12 : 1,
                        sway: mood == .thinking ? sin(time * 2.4) * size * 0.05 : 0,
                        mouthOpening: mood == .speaking ? abs(sin(time * 9) * sin(time * 3.7)) : 0
                    )
                }
            } else {
                figure(lift: 0, openness: 1, sway: 0, mouthOpening: 0)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func figure(lift: CGFloat, openness: CGFloat, sway: CGFloat, mouthOpening: CGFloat) -> some View {
        ZStack {
            antenna.offset(y: -size * 0.40)
            HStack(spacing: size * 0.70) {
                ear
                ear
            }
            .offset(y: size * 0.04)
            head.offset(y: size * 0.05)
            visor(openness: openness, sway: sway, mouthOpening: mouthOpening)
                .animation(.smooth(duration: 0.25)) {
                    $0.offset(x: gaze.width * size * 0.03, y: size * 0.07 + gaze.height * size * 0.02)
                }
        }
        .frame(width: size, height: size)
        // The head leans a little toward what it watches; the face moves more than the head.
        .animation(.smooth(duration: 0.25)) {
            $0.rotationEffect(.degrees(gaze.width * 7), anchor: .bottom)
                .offset(x: gaze.width * size * 0.03, y: gaze.height * size * 0.025)
        }
        .offset(y: lift)
    }

    private var bodyGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.49, green: 0.45, blue: 1.0), Color(red: 0.11, green: 0.74, blue: 0.78)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var head: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
        return shape
            .fill(bodyGradient)
            .overlay {
                shape.fill(
                    LinearGradient(colors: [.white.opacity(0.38), .clear], startPoint: .top, endPoint: .center)
                )
            }
            .overlay { shape.strokeBorder(.white.opacity(0.35), lineWidth: max(size * 0.012, 0.5)) }
            .frame(width: size * 0.78, height: size * 0.70)
    }

    private var ear: some View {
        Capsule()
            .fill(bodyGradient)
            .frame(width: size * 0.13, height: size * 0.26)
    }

    private var antenna: some View {
        VStack(spacing: -size * 0.01) {
            Circle()
                .fill(Color(red: 0.55, green: 1.0, blue: 0.86))
                .frame(width: size * 0.12, height: size * 0.12)
                .shadow(color: Color(red: 0.3, green: 0.95, blue: 0.8).opacity(0.8), radius: size * 0.05)
            Capsule()
                .fill(bodyGradient)
                .frame(width: size * 0.045, height: size * 0.10)
        }
    }

    private func visor(openness: CGFloat, sway: CGFloat, mouthOpening: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 0.17, style: .continuous)
            .fill(Color(red: 0.07, green: 0.08, blue: 0.17))
            .frame(width: size * 0.60, height: size * 0.38)
            .overlay {
                VStack(spacing: size * 0.055) {
                    HStack(spacing: size * 0.15) {
                        eye(openness: openness)
                        eye(openness: openness)
                    }
                    mouth(opening: mouthOpening)
                }
                .offset(x: sway + gaze.width * size * 0.07, y: gaze.height * size * 0.05)
            }
    }

    private func eye(openness: CGFloat) -> some View {
        Capsule()
            .fill(Color(red: 0.55, green: 1.0, blue: 0.86))
            .frame(
                width: size * 0.085,
                height: max(size * 0.13 * (mood == .sleeping ? 0.15 : openness), size * 0.018)
            )
            .frame(height: size * 0.13)
            .shadow(color: Color(red: 0.3, green: 0.95, blue: 0.8).opacity(0.7), radius: size * 0.03)
    }

    private func mouth(opening: CGFloat) -> some View {
        Capsule()
            .fill(Color(red: 0.55, green: 1.0, blue: 0.86).opacity(0.85))
            .frame(width: size * (mood == .thinking ? 0.06 : 0.14), height: size * (0.032 + opening * 0.045))
            // The face keeps its layout while the mouth moves.
            .frame(height: size * 0.032)
    }
}
