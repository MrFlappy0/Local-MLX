import SwiftUI

/// What sits around the head: ears, antenna and accessory.
extension LocalMLXAvatar {
    @ViewBuilder
    func ears(_ look: AvatarStyle) -> some View {
        if look.ears == .cat {
            HStack(spacing: size * 0.30) {
                catEar(look, leaning: -14)
                catEar(look, leaning: 14)
            }
            .offset(y: -size * 0.29)
        } else if look.ears != .none {
            HStack(spacing: size * 0.70) {
                ear(look, isTrailing: false)
                ear(look, isTrailing: true)
            }
            .offset(y: size * 0.04)
        }
    }

    private func ear(_ look: AvatarStyle, isTrailing: Bool) -> some View {
        Group {
            switch look.ears {
            case .round:
                Circle().fill(bodyGradient(look))
                    .frame(width: size * 0.19, height: size * 0.19)
            case .fins:
                AvatarTriangle().fill(bodyGradient(look))
                    .frame(width: size * 0.26, height: size * 0.15)
                    .rotationEffect(.degrees(isTrailing ? 90 : -90))
                    .frame(width: size * 0.15, height: size * 0.26)
            case .bars:
                VStack(spacing: size * 0.025) {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(bodyGradient(look))
                            .frame(width: size * 0.14, height: size * 0.055)
                    }
                }
            case .capsule, .cat, .none:
                Capsule().fill(bodyGradient(look))
                    .frame(width: size * 0.13, height: size * 0.26)
            }
        }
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
    func antenna(_ look: AvatarStyle) -> some View {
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
        case .loop:
            VStack(spacing: -size * 0.01) {
                Circle()
                    .strokeBorder(look.glow.color, lineWidth: size * 0.035)
                    .frame(width: size * 0.14, height: size * 0.14)
                    .shadow(color: look.glow.color.opacity(0.8), radius: size * 0.05 * pulse)
                    .scaleEffect(pulse)
                Capsule()
                    .fill(bodyGradient(look))
                    .frame(width: size * 0.045, height: size * 0.08)
            }
        case .sprout:
            VStack(spacing: -size * 0.02) {
                HStack(spacing: -size * 0.01) {
                    leaf(look, leaning: 28)
                    leaf(look, leaning: -28)
                }
                .scaleEffect(pulse, anchor: .bottom)
                Capsule()
                    .fill(bodyGradient(look))
                    .frame(width: size * 0.045, height: size * 0.12)
            }
        case .none:
            EmptyView()
        }
    }

    private func leaf(_ look: AvatarStyle, leaning degrees: Double) -> some View {
        Ellipse()
            .fill(look.glow.color)
            .frame(width: size * 0.13, height: size * 0.07)
            .rotationEffect(.degrees(degrees))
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

    @ViewBuilder
    func accessory(_ look: AvatarStyle) -> some View {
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
        case .sunglasses:
            HStack(spacing: size * 0.05) {
                shade
                shade
            }
            .overlay { Capsule().fill(.white.opacity(0.85)).frame(width: size * 0.07, height: size * 0.016).offset(y: -size * 0.025) }
            .offset(x: gaze.width * size * 0.06, y: size * 0.035 + gaze.height * size * 0.04)
        case .monocle:
            ZStack {
                lens.overlay { Circle().stroke(.yellow, lineWidth: size * 0.022) }
                Capsule()
                    .fill(.yellow)
                    .frame(width: size * 0.014, height: size * 0.17)
                    .rotationEffect(.degrees(-28))
                    .offset(x: size * 0.12, y: size * 0.16)
            }
            .offset(x: size * 0.135 + gaze.width * size * 0.06, y: size * 0.035 + gaze.height * size * 0.04)
        case .cap:
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: size * 0.22, topTrailingRadius: size * 0.22)
                    .fill(Color(white: 0.34))
                    .frame(width: size * 0.50, height: size * 0.17)
                Capsule()
                    .fill(Color(white: 0.34))
                    .frame(width: size * 0.34, height: size * 0.055)
                    .offset(x: size * 0.23, y: size * 0.075)
                Circle()
                    .fill(look.glow.color)
                    .frame(width: size * 0.065, height: size * 0.065)
            }
            .offset(y: -size * 0.30)
        case .halo:
            Ellipse()
                .stroke(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom), lineWidth: size * 0.035)
                .frame(width: size * 0.48, height: size * 0.11)
                .shadow(color: .yellow.opacity(0.7), radius: size * 0.03)
                .offset(y: -size * 0.44)
        case .flower:
            ZStack {
                ForEach(0..<5, id: \.self) { petal in
                    Circle()
                        .fill(Color(.sRGB, red: 1, green: 0.55, blue: 0.72))
                        .frame(width: size * 0.10, height: size * 0.10)
                        .offset(y: -size * 0.058)
                        .rotationEffect(.degrees(Double(petal) * 72))
                }
                Circle()
                    .fill(.yellow)
                    .frame(width: size * 0.09, height: size * 0.09)
            }
            .offset(x: -size * 0.25, y: -size * 0.25)
        case .headphones:
            ZStack {
                AvatarArc()
                    .stroke(Color(white: 0.34), style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                    .frame(width: size * 0.82, height: size * 0.36)
                    .rotationEffect(.degrees(180))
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

    private var shade: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: size * 0.03,
            bottomLeadingRadius: size * 0.08,
            bottomTrailingRadius: size * 0.08,
            topTrailingRadius: size * 0.03
        )
        .fill(LinearGradient(colors: [Color(white: 0.40), Color(white: 0.05)], startPoint: .topLeading, endPoint: .center))
        .strokeBorder(.white.opacity(0.75), lineWidth: size * 0.012)
        .frame(width: size * 0.20, height: size * 0.125)
    }

    private func cup(_ look: AvatarStyle) -> some View {
        Capsule()
            .fill(Color(white: 0.34))
            .overlay { Capsule().fill(look.glow.color).padding(size * 0.045) }
            .frame(width: size * 0.15, height: size * 0.28)
            .scaleEffect(pulse)
    }
}
