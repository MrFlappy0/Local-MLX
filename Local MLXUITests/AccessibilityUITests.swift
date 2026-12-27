#if os(iOS)
import XCTest

/// Apple's accessibility audit on the main screens, at the default and the largest text sizes.
final class AccessibilityUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func launch(textSize: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-localMLX.hasCompletedFirstLaunchPresentation", "YES",
            "-localMLX.appLockEnabled", "NO",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        if let textSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize]
        }
        app.launch()
        return app
    }

    /// Records each issue with the screen it was found on, and keeps a picture of the screen.
    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // A page change is animated; the picture and the audit are of where it ends.
        Thread.sleep(forTimeInterval: 1)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = screen
        picture.lifetime = .keepAlways
        add(picture)

        var issues: [String] = []
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped]) { issue in
            issues.append("\(screen): \(issue.compactDescription) — \(issue.element?.debugDescription.prefix(200) ?? "?")")
            return true
        }
        if !issues.isEmpty {
            print("A11Y-ISSUES\n" + issues.joined(separator: "\n"))
        }
    }

    @MainActor
    private func tour(_ app: XCUIApplication, suffix: String) throws {
        let chats = app.buttons["Chats"]
        try XCTSkipUnless(chats.waitForExistence(timeout: 30), "This tour is written for the iPhone layout.")
        try audit(app, screen: "Chat\(suffix)")
        chats.tap()
        try audit(app, screen: "Drawer\(suffix)")
        app.buttons["Settings"].firstMatch.tap()
        try audit(app, screen: "Settings\(suffix)")

        for entry in ["Models", "General", "Assistant", "Voice", "Integrations", "iCloud Sync", "Privacy & About"] {
            let row = app.staticTexts[entry].firstMatch
            if !row.waitForExistence(timeout: 5) { app.swipeUp() }
            guard row.exists else {
                XCTFail("\(entry) is missing\(suffix)")
                continue
            }
            row.tap()
            try audit(app, screen: "\(entry)\(suffix)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    @MainActor
    func testIntroductionAtLargestTextSize() throws {
        let app = launch(textSize: "UICTContentSizeCategoryAccessibilityXL")
        app.terminate()
        let index = app.launchArguments.firstIndex(of: "-localMLX.hasCompletedFirstLaunchPresentation")
        app.launchArguments[try XCTUnwrap(index) + 1] = "NO"
        app.launch()

        let next = app.buttons["onboarding.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        for step in 1...4 {
            try audit(app, screen: "Introduction step \(step)")
            XCTAssertTrue(next.isHittable, "Continue is out of reach on step \(step)")
            next.tap()
        }
        try audit(app, screen: "Introduction step 5")
    }

    @MainActor
    func testScreensAtDefaultTextSize() throws {
        try tour(launch(), suffix: "")
    }

    @MainActor
    func testScreensAtLargestTextSize() throws {
        try tour(launch(textSize: "UICTContentSizeCategoryAccessibilityXL"), suffix: " (large text)")
    }
}
#endif
