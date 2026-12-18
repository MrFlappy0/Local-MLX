import SwiftUI

enum LocalMLXTheme {
    static let accent = Color(red: 0.23, green: 0.48, blue: 0.82)
    static let accentWash = accent.opacity(0.11)
    static let accentOutline = accent.opacity(0.24)
#if os(macOS)
    static let canvasBackground = Color(nsColor: .windowBackgroundColor)
    static let cardBackground = Color(nsColor: .controlBackgroundColor)
#else
    static let canvasBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
#endif
    static let subtleFill = Color.primary.opacity(0.045)
    static let surface = Color.primary.opacity(0.035)
    static let raisedSurface = Color.primary.opacity(0.06)
    static let outline = Color.primary.opacity(0.10)
    static let compactCornerRadius: CGFloat = Radius.small
    static let mediumCornerRadius: CGFloat = Radius.medium
    static let cardCornerRadius: CGFloat = Radius.large
    static let contentWidth: CGFloat = 860
}

/// Corner radius tokens. Values match the existing theme radii so adopting them changes no layout.
enum Radius {
    static let small: CGFloat = 10
    static let medium: CGFloat = 14
    static let large: CGFloat = 18
}

/// Text style roles. Each maps to a Dynamic Type text style, so user font scaling still applies.
enum Typography {
    static let sectionTitle: Font = .headline
    static let body: Font = .body
    static let caption: Font = .caption
    static let metadata: Font = .caption2.monospacedDigit()
}

/// Animation helper. Returns nil, meaning no animation, when Reduce Motion is on.
enum Motion {
    static func resolved(_ animation: Animation?, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

extension View {
    /// Shared card shadow, identical to the one used by `localMLXSurface`.
    func cardShadow() -> some View {
        shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }
}

func localizedString(_ key: String.LocalizationValue, locale: Locale) -> String {
    String(localized: key, locale: locale)
}

private struct LocalMLXSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
            }
            .cardShadow()
    }
}

private struct LocalMLXGlassModifier<S: InsettableShape>: ViewModifier {
    var shape: S
    var tint: Color?
    var isInteractive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            let baseGlass: Glass = {
                var glass = Glass.regular
                if let tint {
                    glass = glass.tint(tint)
                }
                if isInteractive {
                    glass = glass.interactive()
                }
                return glass
            }()
            content.glassEffect(baseGlass, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(LocalMLXTheme.outline, lineWidth: 0.75)
                }
        }
    }
}

private struct LocalMLXGlassButtonModifier: ViewModifier {
    var prominent: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else {
            if prominent {
                content.buttonStyle(.borderedProminent)
            } else {
                content.buttonStyle(.bordered)
            }
        }
    }
}

extension View {
    func localMLXSurface(cornerRadius: CGFloat = LocalMLXTheme.cardCornerRadius) -> some View {
        modifier(LocalMLXSurfaceModifier(cornerRadius: cornerRadius))
    }

    func localMLXGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(LocalMLXGlassModifier(shape: shape, tint: tint, isInteractive: interactive))
    }

    func localMLXGlassButton(prominent: Bool = false) -> some View {
        modifier(LocalMLXGlassButtonModifier(prominent: prominent))
    }
}

struct LocalMLXStatusPill: View {
    let title: LocalizedStringKey
    let symbol: String
    var tint: Color = LocalMLXTheme.accent

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.11), in: Capsule())
            .overlay {
                Capsule().strokeBorder(tint.opacity(0.24), lineWidth: 1)
            }
            .accessibilityElement(children: .combine)
    }
}

struct LocalMLXMetricBadge: View {
    let text: String
    let symbol: String
    var tint: Color = .secondary

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.medium).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(LocalMLXTheme.subtleFill, in: Capsule())
            .overlay {
                Capsule().strokeBorder(LocalMLXTheme.outline, lineWidth: 0.75)
            }
    }
}
