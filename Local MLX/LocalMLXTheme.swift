import Foundation
import SwiftUI

enum LocalMLXTheme {
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    /// Three corner radii: controls, cards and the composer. The names say where each one is used.
    enum Radius {
        /// Controls, chips, thumbnails and compact cards.
        static let control: CGFloat = 10
        /// Cards, notices, bubbles and panels.
        static let card: CGFloat = 16
        static let composer: CGFloat = 26
        static let inline = control
        static let small = control
        static let medium = card
        static let large = card
        static let bubble = card
        static let panel = card
    }

    /// Four text styles (title, section, body, detail), so screens name what text does.
    enum Typography {
        static let screenTitle: Font = .title3.weight(.semibold)
        static let sectionTitle: Font = .headline
        static let body: Font = .body
        static let metadata: Font = .caption
        static let sectionLabel: Font = .footnote.weight(.semibold)
        static let code: Font = .system(.caption, design: .monospaced)
    }

    /// Short, restrained motion. Pass `reduceMotion` so animations switch off when the user asks.
    enum Motion {
        static let quick: Animation = .easeOut(duration: 0.15)
        static let standard: Animation = .smooth(duration: 0.25)

        /// Returns nil (no animation) when Reduce Motion is on.
        static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : animation
        }
    }

    /// Builds a colour that adapts to light and dark appearance without asset catalog entries.
    ///
    /// Nonisolated on purpose: the system resolves these colours from its rendering thread too, and a
    /// main-actor closure stops the app there.
    nonisolated static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let (r, g, b) = isDark ? dark : light
            return NSColor(red: r, green: g, blue: b, alpha: 1)
        })
        #else
        Color(uiColor: UIColor { traits in
            let (r, g, b) = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
        #endif
    }

    /// Named surfaces for screens. They point at the existing colours, so no screen changes colour yet.
    enum Surface {
        static let canvas: Color = LocalMLXTheme.canvasBackground
        static let card: Color = LocalMLXTheme.cardBackground
        static let subtle: Color = LocalMLXTheme.subtleFill
        static let hairline: Color = LocalMLXTheme.hairline
    }

    /// Named elevations. `floating` is the shadow used by cards and floating controls.
    enum Elevation {
        static let none: Color = .clear
        static let floating: Color = LocalMLXTheme.cardShadow
    }

    /// Clear blue accent, used for selection and the primary action only.
    static let accent = adaptive(light: (0.04, 0.42, 1.0), dark: (0.25, 0.53, 1.0))
    static let accentWash = accent.opacity(0.12)
    static let accentOutline = accent.opacity(0.30)
    static let successTint = Color.green
    static let warningTint = Color.orange
    static let dangerTint = Color.red

    /// Plain white canvas in light mode, neutral graphite in dark mode.
    static let canvasBackground = adaptive(light: (1.0, 1.0, 1.0), dark: (0.11, 0.11, 0.12))
    /// Behind grouped settings, so their cards stand out from the page.
    static let groupedBackground = adaptive(light: (0.949, 0.949, 0.969), dark: (0.11, 0.11, 0.12))
    /// Raised surfaces (composer, cards, menus).
    static let cardBackground = adaptive(light: (1.0, 1.0, 1.0), dark: (0.16, 0.16, 0.17))

    static let subtleFill = Color.primary.opacity(0.05)
    static let surface = Color.primary.opacity(0.04)
    static let raisedSurface = Color.primary.opacity(0.07)
    static let outline = Color.primary.opacity(0.10)
    static let hairline = Color.primary.opacity(0.08)
    static let cardShadow = Color.black.opacity(0.05)

    static let compactCornerRadius: CGFloat = Radius.small
    static let mediumCornerRadius: CGFloat = Radius.medium
    static let cardCornerRadius: CGFloat = Radius.large
    static let contentWidth: CGFloat = 800
    static let wideContentWidth: CGFloat = 1_120
    /// Aligned with the transcript column so the composer and messages share one reading edge.
    static let chatComposerWidth: CGFloat = ChatStyle.columnWidth
}

/// Shared geometry for the chat screen, so the transcript, bubbles and composer stay aligned.
enum ChatStyle {
    /// Reading column for assistant text and the composer (macOS, iPad and iPhone margins apply outside it).
    static let columnWidth: CGFloat = 760
    static let userBubbleMaxWidth: CGFloat = 560
    static let userBubbleCornerRadius: CGFloat = LocalMLXTheme.Radius.bubble
    /// Quiet neutral bubble for the user's prompts.
    static let userBubbleFill = LocalMLXTheme.adaptive(light: (0.945, 0.945, 0.95), dark: (0.22, 0.22, 0.23))
    static let composerCornerRadius: CGFloat = LocalMLXTheme.Radius.composer
}

extension View {
    /// Grows the hit area to 44 pt on touch devices. Apply inside a button or menu label.
    @ViewBuilder
    func localMLXTouchTarget() -> some View {
        #if os(iOS)
        frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        #else
        self
        #endif
    }

    /// A navigation title that follows a language change right away. The bars do not look up
    /// a title key again when only the environment locale changes, so pass them the string.
    func localizedNavigationTitle(_ title: String.LocalizationValue) -> some View {
        modifier(LocalizedNavigationTitle(title: title))
    }
}

private struct LocalizedNavigationTitle: ViewModifier {
    @Environment(\.locale) private var locale
    let title: String.LocalizationValue

    func body(content: Content) -> some View {
        content.navigationTitle(localizedString(title, locale: locale))
    }
}

private struct LocalMLXSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(LocalMLXTheme.cardBackground)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
            }
    }
}

private struct LocalMLXGlassModifier<S: InsettableShape>: ViewModifier {
    var shape: S
    var tint: Color?
    var isInteractive: Bool

    func body(content: Content) -> some View {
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
    }
}

private struct LocalMLXGlassButtonModifier: ViewModifier {
    var prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.glass)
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

    /// Floating chrome (composer, popovers, toolbar pills) uses Liquid Glass. Content stays on standard surfaces.
    func localMLXFloatingGlass(interactive: Bool = false) -> some View {
        localMLXGlass(
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.composer, style: .continuous),
            interactive: interactive
        )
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
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.10), in: Capsule())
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
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(LocalMLXTheme.subtleFill, in: Capsule())
            .accessibilityElement(children: .combine)
    }
}
