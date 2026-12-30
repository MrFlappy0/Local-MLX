import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension PaletteColor {
    /// The role as a colour that follows the appearance and Increase Contrast.
    nonisolated var color: Color {
        Color.dynamic { isDark, isHighContrast in
            PaletteColor.components(hex(isDark: isDark, isHighContrast: isHighContrast))
        }
    }
}

extension Color {
    /// Nonisolated on purpose: the system resolves these colours from its rendering thread too, and a
    /// main-actor closure stops the app there.
    nonisolated static func dynamic(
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
}
