import Foundation
import Testing
@testable import Local_MLX

@Suite("Interface language")
struct AppLanguageTests {
    @Test("displayed strings follow the chosen language, not the system one", arguments: [
        ("en", "Likely fits"),
        ("fr", "Devrait tenir en mémoire"),
        ("es", "Probablemente cabe"),
        ("zh-Hans", "可能适用")
    ])
    func lookupFollowsChosenLanguage(code: String, expected: String) {
        #expect(localizedString("Likely fits", locale: AppLanguage.locale(for: code)) == expected)
    }

    @Test("interpolated strings follow the chosen language")
    func interpolationFollowsChosenLanguage() {
        let speed = "12"
        #expect(localizedString("\(speed) downloaded", locale: Locale(identifier: "en")) == "12 downloaded")
        #expect(localizedString("\(speed) downloaded", locale: Locale(identifier: "fr")) != "12 downloaded")
    }
}
