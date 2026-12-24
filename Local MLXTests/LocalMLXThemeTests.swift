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
}
