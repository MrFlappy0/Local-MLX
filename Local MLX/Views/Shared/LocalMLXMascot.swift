import SwiftUI

/// Local MLX's own mascot: a small processor chip with pins and a face. Purely decorative.
struct LocalMLXMascot: View {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 76

    private let bodyColor = LocalMLXTheme.adaptive(light: (0.09, 0.64, 0.60), dark: (0.20, 0.74, 0.69))
    private let pinColor = LocalMLXTheme.adaptive(light: (0.05, 0.45, 0.43), dark: (0.11, 0.52, 0.49))

    var body: some View {
        ZStack {
            HStack(spacing: size * 0.72) {
                pins
                pins
            }
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(bodyColor)
                .frame(width: size * 0.78, height: size * 0.78)
            VStack(spacing: size * 0.09) {
                HStack(spacing: size * 0.18) {
                    eye
                    eye
                }
                Capsule()
                    .fill(.black.opacity(0.75))
                    .frame(width: size * 0.18, height: size * 0.05)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var pins: some View {
        VStack(spacing: size * 0.11) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule()
                    .fill(pinColor)
                    .frame(width: size * 0.14, height: size * 0.08)
            }
        }
    }

    private var eye: some View {
        Circle()
            .fill(.black.opacity(0.8))
            .frame(width: size * 0.11, height: size * 0.11)
    }
}

#Preview("Mascot") {
    LocalMLXMascot()
        .padding()
}
