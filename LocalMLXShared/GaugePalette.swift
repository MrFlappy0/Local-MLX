import Foundation

/// One colour role as sRGB hex values, for light and dark and optionally for Increase Contrast.
/// Kept as plain numbers so the contrast of every pair can be tested.
nonisolated struct PaletteColor: Equatable, Sendable {
    let light: UInt32
    let dark: UInt32
    var lightHighContrast: UInt32?
    var darkHighContrast: UInt32?

    func hex(isDark: Bool, isHighContrast: Bool) -> UInt32 {
        if isDark { return isHighContrast ? darkHighContrast ?? dark : dark }
        return isHighContrast ? lightHighContrast ?? light : light
    }

    static func components(_ hex: UInt32) -> (red: Double, green: Double, blue: Double) {
        (
            Double((hex >> 16) & 0xFF) / 255,
            Double((hex >> 8) & 0xFF) / 255,
            Double(hex & 0xFF) / 255
        )
    }

    /// WCAG 2 contrast ratio, from 1 to 21.
    static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let (red, green, blue) = components(hex)
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// The colour roles of the app. Views use them through `LocalMLXTheme`.
nonisolated enum GaugePalette {
    // Surfaces
    static let canvas = PaletteColor(light: 0xFFFFFF, dark: 0x16181C)
    static let sidebar = PaletteColor(light: 0xF4F5F8, dark: 0x111316)
    static let raised = PaletteColor(light: 0xFFFFFF, dark: 0x1F2228)
    static let well = PaletteColor(light: 0xF3F4F7, dark: 0x111316)
    static let bubble = PaletteColor(light: 0xEEF0F4, dark: 0x262A31)
    static let selection = PaletteColor(light: 0xE4E8EF, dark: 0x2A2F38)

    // Text
    static let ink = PaletteColor(light: 0x15171C, dark: 0xF1F2F5)
    static let inkSecondary = PaletteColor(light: 0x565B67, dark: 0xA3A9B5)
    static let inkTertiary = PaletteColor(
        light: 0x656A76, dark: 0x949AA6, lightHighContrast: 0x565B67, darkHighContrast: 0xA3A9B5
    )

    // The one blue
    static let accent = PaletteColor(light: 0x0A5FE0, dark: 0x5B9BFF)
    /// Behind white labels: `accent` is too light for them in dark mode.
    static let accentFill = PaletteColor(light: 0x0A5FE0, dark: 0x2A70EA)
    static let accentPressed = PaletteColor(light: 0x084FBD, dark: 0x1F6AE8)
    static let accentWash = PaletteColor(light: 0xE8F0FD, dark: 0x1B2740)

    // Meaning
    static let success = PaletteColor(light: 0x1B7A3D, dark: 0x5FCF86)
    static let warning = PaletteColor(light: 0x8A5200, dark: 0xFFB454)
    static let critical = PaletteColor(light: 0xB3261E, dark: 0xFF8A80)
    // The same three behind white labels
    static let successFill = PaletteColor(light: 0x1B7A3D, dark: 0x1F7F42)
    static let warningFill = PaletteColor(light: 0x8A5200, dark: 0xA86400)
    static let criticalFill = PaletteColor(light: 0xB3261E, dark: 0xC9372D)

    // Gauge
    static let gaugeWorking = PaletteColor(light: 0x4888EA, dark: 0x3A6FC4)
    static let gaugeTrack = PaletteColor(light: 0xE1E5EC, dark: 0x2E333C)
    static let gaugeOutline = PaletteColor(light: 0x767C88, dark: 0x828996)

    static let hairline = PaletteColor(
        light: 0xDDE0E6, dark: 0x2E323A, lightHighContrast: 0x767C88, darkHighContrast: 0x828996
    )
}
