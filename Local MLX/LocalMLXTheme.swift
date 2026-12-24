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

/// The interface language picked in Settings, readable from views and services alike.
nonisolated enum AppLanguage {
    static let storageKey = LocalMLXPreferenceKeys.interfaceLanguage
    static let defaultCode = "en"

    static var locale: Locale {
        locale(for: UserDefaults.standard.string(forKey: storageKey) ?? defaultCode)
    }

    static func locale(for code: String) -> Locale {
        switch code {
        case "en", "fr", "zh-Hans", "es", "hi", "ar", "pt-BR", "ru": Locale(identifier: code)
        default: .current
        }
    }
}

/// Looks up a displayed string in the interface language. `String(localized:locale:)` only
/// formats with its locale; `LocalizedStringResource` also uses it to pick the translation.
/// Do not use it for model prompts or stored values.
nonisolated func localizedString(_ key: String.LocalizationValue, locale: Locale = AppLanguage.locale) -> String {
    String(localized: LocalizedStringResource(key, locale: locale))
}

/// Byte counts written in the interface language.
nonisolated func formattedBytes(_ bytes: some BinaryInteger, style: ByteCountFormatStyle.Style = .file) -> String {
    Int64(clamping: bytes).formatted(.byteCount(style: style).locale(AppLanguage.locale))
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

/// Groups floating Liquid Glass elements so they render in one pass and blend when they touch.
struct LocalMLXGlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        GlassEffectContainer(spacing: spacing) {
            content
        }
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

/// Shows the model state with a symbol, its title and, when there is one, the model name.
struct LocalMLXModelStateBadge: View {
    let state: LocalModelState

    private var tint: Color {
        switch state {
        case .none: .secondary
        case .loading: LocalMLXTheme.warningTint
        case .ready: LocalMLXTheme.successTint
        case .failed: LocalMLXTheme.dangerTint
        }
    }

    private var symbol: String {
        switch state {
        case .none: "circle"
        case .loading: "arrow.triangle.2.circlepath"
        case .ready: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.xs) {
            Image(systemName: symbol)
            Text(state.title)
            if let name = state.modelName, !name.isEmpty {
                Text(name).foregroundStyle(.secondary)
            }
        }
        .font(LocalMLXTheme.Typography.metadata.weight(.medium))
        .foregroundStyle(tint)
        .lineLimit(1)
        .padding(.horizontal, LocalMLXTheme.Spacing.sm)
        .padding(.vertical, LocalMLXTheme.Spacing.xs)
        .background(tint.opacity(0.11), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// A grouped container on the shared surface, used for settings and detail cards.
struct LocalMLXCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(LocalMLXTheme.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .localMLXSurface()
    }
}

/// A list row with a leading block, a flexible gap and a trailing accessory.
struct LocalMLXListRow<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            leading
            Spacer(minLength: LocalMLXTheme.Spacing.sm)
            trailing
        }
        .padding(.vertical, LocalMLXTheme.Spacing.sm)
        .padding(.horizontal, LocalMLXTheme.Spacing.md)
        .contentShape(Rectangle())
    }
}
