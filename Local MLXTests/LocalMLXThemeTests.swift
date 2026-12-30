import SwiftUI
import Testing
@testable import Local_MLX

@Suite("Theme tokens")
@MainActor
struct LocalMLXThemeTests {
    @Test("there are three radii: controls, cards and the composer")
    func threeRadii() {
        let radii: Set<CGFloat> = [
            LocalMLXTheme.Radius.inline, LocalMLXTheme.Radius.small, LocalMLXTheme.Radius.control,
            LocalMLXTheme.Radius.medium, LocalMLXTheme.Radius.large, LocalMLXTheme.Radius.bubble,
            LocalMLXTheme.Radius.panel, LocalMLXTheme.Radius.composer
        ]
        #expect(radii == [10, 16, 26])
    }

    @Test("surface tokens reuse the existing theme colours")
    func surfaceTokensAlias() {
        #expect(LocalMLXTheme.Surface.canvas == LocalMLXTheme.canvasBackground)
        #expect(LocalMLXTheme.Surface.card == LocalMLXTheme.cardBackground)
        #expect(LocalMLXTheme.Surface.subtle == LocalMLXTheme.subtleFill)
        #expect(LocalMLXTheme.Surface.hairline == LocalMLXTheme.hairline)
    }

    @Test("floating elevation uses the existing card shadow and none is clear")
    func elevationTokens() {
        #expect(LocalMLXTheme.Elevation.floating == LocalMLXTheme.cardShadow)
        #expect(LocalMLXTheme.Elevation.none == Color.clear)
    }

    private static let textOnSurface: [(String, PaletteColor, [PaletteColor])] = {
        let quiet = [GaugePalette.canvas, GaugePalette.sidebar, GaugePalette.raised, GaugePalette.well]
        let filled = [GaugePalette.bubble, GaugePalette.selection]
        return [
            ("ink", GaugePalette.ink, quiet + filled),
            ("inkSecondary", GaugePalette.inkSecondary, quiet + filled),
            ("inkTertiary", GaugePalette.inkTertiary, quiet),
            ("accent", GaugePalette.accent, quiet + [GaugePalette.accentWash]),
            ("success", GaugePalette.success, quiet),
            ("warning", GaugePalette.warning, quiet),
            ("critical", GaugePalette.critical, quiet)
        ]
    }()

    @Test("text colours reach 4.5:1 on their surfaces, in every appearance")
    func textContrast() {
        for (name, text, surfaces) in Self.textOnSurface {
            for surface in surfaces {
                for isDark in [false, true] {
                    for isHighContrast in [false, true] {
                        let ratio = PaletteColor.contrast(
                            text.hex(isDark: isDark, isHighContrast: isHighContrast),
                            surface.hex(isDark: isDark, isHighContrast: isHighContrast)
                        )
                        #expect(ratio >= 4.5, "\(name), dark: \(isDark), high contrast: \(isHighContrast)")
                    }
                }
            }
        }
    }

    @Test("a white label is readable on every fill made for it, and not on the dark accent")
    func whiteLabels() {
        let fills = [
            GaugePalette.accentFill, GaugePalette.accentPressed, GaugePalette.successFill,
            GaugePalette.warningFill, GaugePalette.criticalFill
        ]
        for fill in fills {
            #expect(PaletteColor.contrast(0xFFFFFF, fill.light) >= 4.5)
            #expect(PaletteColor.contrast(0xFFFFFF, fill.dark) >= 4.5)
        }
        #expect(PaletteColor.contrast(0xFFFFFF, GaugePalette.accent.dark) < 4.5)
    }

    @Test("the gauge and its outline stand out from the surfaces they are drawn on")
    func gaugeContrast() {
        for surface in [GaugePalette.canvas, GaugePalette.sidebar, GaugePalette.raised] {
            for part in [GaugePalette.gaugeOutline, GaugePalette.accent] {
                #expect(PaletteColor.contrast(part.light, surface.light) >= 3)
                #expect(PaletteColor.contrast(part.dark, surface.dark) >= 3)
            }
        }
    }
}
