import XCTest

/// The welcome window on a new install: three steps, theme and colour applied live.
final class OnboardingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES", "-ShowOnboarding"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func attachWindow(_ name: String) {
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testWelcomeThemeColorAndShortcuts() {
        XCTAssertTrue(element("onboarding.title").waitForExistence(timeout: 10))
        XCTAssertTrue(element("onboarding.browse").exists)
        attachWindow("Welcome")
        element("onboarding.next").click()

        element("onboarding.theme.Light").click()
        element("accent.blue").click()
        XCTAssertTrue(element("accent.blue").isSelected)
        attachWindow("Theme and color")
        element("onboarding.next").click()

        XCTAssertTrue(app.staticTexts["Learn the basic keyboard shortcuts."].waitForExistence(timeout: 3))
        attachWindow("Shortcuts")
        element("onboarding.back").click()
        XCTAssertTrue(element("accent.blue").waitForExistence(timeout: 3), "Back didn't return to theme and color")
        element("onboarding.next").click()
        element("onboarding.next").click()
        XCTAssertFalse(element("onboarding.title").waitForExistence(timeout: 2))
        XCTAssertFalse(element("onboarding.next").exists, "Finish didn't close the welcome")

        // The choice shows in Settings.
        app.typeKey(",", modifierFlags: .command)
        element("settings.Interface").click()
        XCTAssertTrue(element("accent.blue").waitForExistence(timeout: 3))
        XCTAssertTrue(element("accent.blue").isSelected)
    }
}
