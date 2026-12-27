import XCTest

/// Launches the app and opens its screens one after the other, so a crash shows up here first.
/// Nothing is downloaded or loaded: models need a real device.
final class ScreenTourUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(showsIntroduction: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        // Arguments override the saved preferences for this launch only.
        app.launchArguments = [
            "-localMLX.hasCompletedFirstLaunchPresentation", showsIntroduction ? "NO" : "YES",
            "-localMLX.appLockEnabled", "NO",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        app.launch()
        return app
    }

    @MainActor
    func testLaunches() {
        let app = launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
    }

    #if os(iOS)
    @MainActor
    func testIntroductionReachesItsLastStep() {
        let app = launch(showsIntroduction: true)
        let next = app.buttons["onboarding.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        for _ in 0..<4 {
            next.tap()
        }
        XCTAssertTrue(app.otherElements["Step 5 of 5"].waitForExistence(timeout: 10)
            || app.staticTexts["Step 5 of 5"].exists)
        app.buttons["Skip"].tap()
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testEverySettingsPageOpens() throws {
        let app = launch()
        let chats = app.buttons["Chats"]
        try XCTSkipUnless(chats.waitForExistence(timeout: 30), "This tour is written for the iPhone layout.")
        chats.tap()
        app.buttons["Settings"].firstMatch.tap()

        let entries = [
            "Models", "Documents", "General", "Assistant", "Voice", "Integrations", "iCloud Sync",
            "Privacy & About",
        ]
        for entry in entries {
            let row = app.staticTexts[entry].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(entry) is missing")
            row.tap()
            XCTAssertEqual(app.state, .runningForeground, "\(entry) stopped the app")
            let back = app.navigationBars.buttons.element(boundBy: 0)
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            back.tap()
        }
    }

    @MainActor
    func testDrawerOpensOtherScreens() throws {
        let app = launch()
        let chats = app.buttons["Chats"]
        try XCTSkipUnless(chats.waitForExistence(timeout: 30), "This tour is written for the iPhone layout.")
        chats.tap()
        XCTAssertTrue(app.buttons["New Chat"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["New Chat"].firstMatch.tap()
        XCTAssertTrue(chats.waitForExistence(timeout: 10))
    }
    #else
    @MainActor
    func testEveryMacSectionOpens() {
        let app = launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 30))
        for key in ["2", "3", "4", "5", "6", "7", "1"] {
            app.typeKey(key, modifierFlags: .command)
            XCTAssertEqual(app.state, .runningForeground, "⌘\(key) stopped the app")
        }
    }
    #endif
}
