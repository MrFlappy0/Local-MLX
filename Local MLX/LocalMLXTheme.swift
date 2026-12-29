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
        static let xxxl: CGFloat = 48
    }

    /// Row heights and icon button sizes of the chat and the sidebar.
    enum Metrics {
        #if os(iOS)
        static let rowHeight: CGFloat = 44
        static let iconButton: CGFloat = 44
        static let readoutHeight: CGFloat = 44
        #else
        static let rowHeight: CGFloat = 32
        static let iconButton: CGFloat = 28
        static let readoutHeight: CGFloat = 32
        #endif
        static let rowPadding: CGFloat = 10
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
        /// Measures: memory, tokens, speed.
        static let readout: Font = .system(.caption, design: .monospaced)
        static let heroTitle: Font = .largeTitle.weight(.semibold)
    }

    /// Short, restrained motion. Pass `reduceMotion` so animations switch off when the user asks.
    enum Motion {
        static let quick: Animation = .easeOut(duration: 0.15)
        static let standard: Animation = .smooth(duration: 0.25)
        /// Gauge fills. No bounce: a measure never overshoots its value.
        static let gauge: Animation = .spring(duration: 0.5, bounce: 0)

        /// Returns nil (no animation) when Reduce Motion is on.
        static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : animation
        }
    }

    /// Builds a colour that adapts to light and dark appearance without asset catalog entries.
    nonisolated static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        resolved { isDark, _ in isDark ? dark : light }
    }

    /// A palette role, following the appearance and Increase Contrast.
    nonisolated static func color(_ role: PaletteColor) -> Color {
        resolved { isDark, isHighContrast in
            PaletteColor.components(role.hex(isDark: isDark, isHighContrast: isHighContrast))
        }
    }

    /// Nonisolated on purpose: the system resolves these colours from its rendering thread too, and a
    /// main-actor closure stops the app there.
    private nonisolated static func resolved(
        _ components: @escaping @Sendable (_ isDark: Bool, _ isHighContrast: Bool) -> (Double, Double, Double)
    ) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [
                .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua
            ])
            let isDark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
            let isHighContrast = match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
            let (r, g, b) = components(isDark, isHighContrast)
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        })
        #else
        Color(uiColor: UIColor { traits in
            let (r, g, b) = components(traits.userInterfaceStyle == .dark, traits.accessibilityContrast == .high)
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
        #endif
    }

    /// Named surfaces for screens.
    enum Surface {
        static let canvas: Color = LocalMLXTheme.canvasBackground
        static let card: Color = LocalMLXTheme.cardBackground
        static let sidebar: Color = LocalMLXTheme.color(GaugePalette.sidebar)
        /// Recessed areas: code, the composer's readout strip, quiet chips.
        static let well: Color = LocalMLXTheme.color(GaugePalette.well)
        static let bubble: Color = LocalMLXTheme.color(GaugePalette.bubble)
        /// The current row. Neutral: the accent is kept for actions and the gauge.
        static let selection: Color = LocalMLXTheme.color(GaugePalette.selection)
        static let subtle: Color = LocalMLXTheme.subtleFill
        static let hairline: Color = LocalMLXTheme.hairline
    }

    /// Named elevations. `floating` is the shadow used by cards and floating controls.
    enum Elevation {
        static let none: Color = .clear
        static let floating: Color = LocalMLXTheme.cardShadow
    }

    /// Text colours that pass WCAG AA on every surface above, unlike the system's secondary label.
    enum Ink {
        static let primary: Color = LocalMLXTheme.color(GaugePalette.ink)
        static let secondary: Color = LocalMLXTheme.color(GaugePalette.inkSecondary)
        /// Not on `Surface.selection` or `Surface.bubble`.
        static let tertiary: Color = LocalMLXTheme.color(GaugePalette.inkTertiary)
    }

    enum GaugeColor {
        static let weights: Color = LocalMLXTheme.accent
        static let working: Color = LocalMLXTheme.color(GaugePalette.gaugeWorking)
        static let track: Color = LocalMLXTheme.color(GaugePalette.gaugeTrack)
        static let outline: Color = LocalMLXTheme.color(GaugePalette.gaugeOutline)
    }

    /// The one blue, for text and icons. Behind a white label use `accentFill`.
    static let accent = color(GaugePalette.accent)
    static let accentFill = color(GaugePalette.accentFill)
    static let accentPressed = color(GaugePalette.accentPressed)
    static let accentWash = color(GaugePalette.accentWash)
    static let accentOutline = accent.opacity(0.55)
    static let successTint = color(GaugePalette.success)
    static let warningTint = color(GaugePalette.warning)
    static let dangerTint = color(GaugePalette.critical)
    // Behind a white label.
    static let successFill = color(GaugePalette.successFill)
    static let warningFill = color(GaugePalette.warningFill)
    static let dangerFill = color(GaugePalette.criticalFill)

    static let canvasBackground = color(GaugePalette.canvas)
    /// Behind grouped settings, so their cards stand out from the page.
    static let groupedBackground = color(GaugePalette.sidebar)
    /// Raised surfaces (composer, cards, menus).
    static let cardBackground = color(GaugePalette.raised)

    static let subtleFill = Color.primary.opacity(0.05)
    static let surface = Color.primary.opacity(0.04)
    static let raisedSurface = Color.primary.opacity(0.07)
    static let outline = color(GaugePalette.hairline)
    static let hairline = color(GaugePalette.hairline)
    static let cardShadow = Color.black.opacity(0.08)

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
    static let columnWidth: CGFloat = 720
    static let userBubbleMaxWidth: CGFloat = 560
    static let userBubbleCornerRadius: CGFloat = LocalMLXTheme.Radius.bubble
    /// Quiet neutral bubble for the user's prompts.
    static let userBubbleFill = LocalMLXTheme.Surface.bubble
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
            content.buttonStyle(.glassProminent).tint(LocalMLXTheme.accentFill)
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

    /// The main action of a screen: a white label on the fill made for it.
    func localMLXProminentButton() -> some View {
        buttonStyle(.borderedProminent).tint(LocalMLXTheme.accentFill)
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
