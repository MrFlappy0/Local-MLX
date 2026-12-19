import SwiftUI
import Testing
@testable import Local_MLX

@Suite("Theme tokens")
@MainActor
struct LocalMLXThemeTests {
    @Test("radii increase from small to composer")
    func radiiAscend() {
        #expect(LocalMLXTheme.Radius.small < LocalMLXTheme.Radius.medium)
        #expect(LocalMLXTheme.Radius.medium < LocalMLXTheme.Radius.large)
        #expect(LocalMLXTheme.Radius.large < LocalMLXTheme.Radius.bubble)
        #expect(LocalMLXTheme.Radius.bubble < LocalMLXTheme.Radius.composer)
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
