import SwiftUI

/// What shows on the visor: eyes, mouth and cheeks.
extension LocalMLXAvatar {
    func eye(_ look: AvatarStyle, openness: CGFloat, isTrailing: Bool) -> some View {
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
                closedEye(look, openness: shut)
            case .ring:
                Ellipse().strokeBorder(look.glow.color, lineWidth: size * 0.03)
                    .frame(width: size * 0.11, height: max(size * 0.11 * shut, size * 0.03))
            case .heart:
                Image(systemName: "heart.fill")
                    .resizable()
                    .foregroundStyle(look.glow.color)
                    .frame(width: size * 0.115, height: max(size * 0.10 * shut, size * 0.018))
            case .wink:
                if isTrailing {
                    closedEye(look, openness: shut)
                } else {
                    Capsule().fill(look.glow.color)
                        .frame(width: size * 0.085, height: height)
                }
            }
        }
        .frame(width: size * 0.12, height: size * 0.13)
        .shadow(color: look.glow.color.opacity(0.7), radius: size * 0.03)
        .animation(.smooth(duration: 0.3), value: mood)
    }

    private func closedEye(_ look: AvatarStyle, openness: CGFloat) -> some View {
        AvatarArc()
            .stroke(look.glow.color, style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round))
            .frame(width: size * 0.10, height: size * 0.06 * openness)
            .rotationEffect(.degrees(180))
    }

    @ViewBuilder
    func mouth(_ look: AvatarStyle, opening: CGFloat) -> some View {
        let color = look.glow.color.opacity(0.85)
        let line = StrokeStyle(lineWidth: size * 0.028, lineCap: .round)
        // A shaped mouth rests; talking and thinking use the capsule that moves.
        let rests = opening == 0 && mood != .thinking
        // The face keeps its layout while the mouth moves.
        Group {
            if look.mouth == .none && mood != .speaking {
                Color.clear
            } else if rests && look.mouth == .smile {
                AvatarArc()
                    .stroke(color, style: line)
                    .frame(width: size * 0.15, height: size * 0.045)
            } else if rests && look.mouth == .grin {
                AvatarGrin()
                    .fill(color)
                    .frame(width: size * 0.17, height: size * 0.065)
            } else if rests && look.mouth == .open {
                Circle()
                    .stroke(color, style: line)
                    .frame(width: size * 0.055, height: size * 0.055)
            } else if rests && look.mouth == .cat {
                HStack(spacing: 0) {
                    AvatarArc().stroke(color, style: line).frame(width: size * 0.07, height: size * 0.035)
                    AvatarArc().stroke(color, style: line).frame(width: size * 0.07, height: size * 0.035)
                }
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: size * (mood == .thinking ? 0.06 : 0.14), height: size * (0.032 + opening * 0.05))
            }
        }
        .frame(width: size * 0.16, height: size * 0.032)
    }

    @ViewBuilder
    func cheeks(_ look: AvatarStyle) -> some View {
        switch look.cheeks {
        case .none:
            EmptyView()
        case .blush:
            HStack(spacing: size * 0.28) {
                blush
                blush
            }
        case .freckles:
            HStack(spacing: size * 0.27) {
                freckles(look)
                freckles(look)
            }
        }
    }

    private var blush: some View {
        Ellipse()
            .fill(Color(.sRGB, red: 1, green: 0.42, blue: 0.62).opacity(0.85))
            .frame(width: size * 0.09, height: size * 0.05)
    }

    private func freckles(_ look: AvatarStyle) -> some View {
        HStack(spacing: size * 0.012) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(look.glow.color.opacity(0.85))
                    .frame(width: size * 0.028, height: size * 0.028)
                    .offset(y: index == 1 ? size * 0.018 : 0)
            }
        }
    }
}
