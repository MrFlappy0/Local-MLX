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

    /// Corner radii shared by cards, notices, bubbles and the composer.
    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 14
        static let bubble: CGFloat = 18
        static let composer: CGFloat = 22
    }

    /// Semantic type roles, so screens name what text does instead of choosing a size.
    enum Typography {
        static let screenTitle: Font = .title3.weight(.semibold)
        static let sectionTitle: Font = .headline
        static let body: Font = .body
        static let metadata: Font = .caption
        static let sectionLabel: Font = .caption.weight(.semibold)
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

    static let accent = Color(red: 0.23, green: 0.48, blue: 0.82)
    static let accentWash = accent.opacity(0.11)
    static let accentOutline = accent.opacity(0.24)
    static let successTint = Color.green
    static let warningTint = Color.orange
    static let dangerTint = Color.red

#if os(macOS)
    static let canvasBackground = Color(nsColor: .windowBackgroundColor)
    static let cardBackground = Color(nsColor: .controlBackgroundColor)
#else
    static let canvasBackground = Color(uiColor: .systemBackground)
    static let cardBackground = Color(uiColor: .secondarySystemBackground)
#endif

    static let subtleFill = Color.primary.opacity(0.045)
    static let surface = Color.primary.opacity(0.035)
    static let raisedSurface = Color.primary.opacity(0.06)
    static let outline = Color.primary.opacity(0.10)
    static let hairline = Color.primary.opacity(0.08)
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
    static let columnWidth: CGFloat = 760
    static let userBubbleMaxWidth: CGFloat = 560
    static let userBubbleCornerRadius: CGFloat = LocalMLXTheme.Radius.bubble
    static let userBubbleFill = Color.primary.opacity(0.07)
    static let composerCornerRadius: CGFloat = LocalMLXTheme.Radius.composer
    static let composerShadow = Color.black.opacity(0.06)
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
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(LocalMLXTheme.subtleFill, in: Capsule())
            .overlay {
                Capsule().strokeBorder(LocalMLXTheme.outline, lineWidth: 0.75)
            }
            .accessibilityElement(children: .combine)
    }
}
