import SwiftUI

/// The round button that ends the composer row: send or talk, and stop.
struct ComposerPrimaryButtonStyle: ButtonStyle {
    enum Kind {
        case send, stop
    }

    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, kind: kind)
    }

    private struct Face: View {
        let configuration: Configuration
        let kind: Kind

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

        private var diameter: CGFloat {
            #if os(iOS)
            let base: CGFloat = 36
            #else
            let base: CGFloat = 34
            #endif
            // Capped so large text sizes leave room for the model name.
            return min(base * typeScale, 52)
        }

        var body: some View {
            configuration.label
                .font(.subheadline.weight(.semibold))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .foregroundStyle(symbolColor)
                .frame(width: diameter, height: diameter)
                .background(fill, in: Circle())
                .opacity(kind == .stop && configuration.isPressed ? 0.8 : 1)
                #if os(iOS)
                .frame(minWidth: 44, minHeight: 44)
                #else
                .contentShape(.focusEffect, Circle())
                #endif
                .contentShape(Circle())
        }

        private var fill: Color {
            guard isEnabled else { return LocalMLXTheme.GaugeColor.track }
            switch kind {
            case .send: return configuration.isPressed ? LocalMLXTheme.accentPressed : LocalMLXTheme.accentFill
            case .stop: return LocalMLXTheme.Ink.primary
            }
        }

        private var symbolColor: Color {
            guard isEnabled else { return LocalMLXTheme.Ink.secondary }
            return kind == .send ? .white : LocalMLXTheme.canvasBackground
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        Button("Send Message", systemImage: "arrow.up") {}
            .buttonStyle(ComposerPrimaryButtonStyle(kind: .send))
        Button("Stop Generation", systemImage: "stop.fill") {}
            .buttonStyle(ComposerPrimaryButtonStyle(kind: .stop))
        Button("Send Message", systemImage: "arrow.up") {}
            .buttonStyle(ComposerPrimaryButtonStyle(kind: .send))
            .disabled(true)
    }
    .labelStyle(.iconOnly)
    .padding()
}
