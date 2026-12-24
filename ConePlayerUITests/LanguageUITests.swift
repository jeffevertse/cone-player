import XCTest

/// Settings › Interface › Language switches the app between Dutch and English at once,
/// without a relaunch.
final class LanguageUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES",
            "-appLanguage", "nl", "-settingsPane", "Interface",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    /// Any element with this label: a text, or a button such as a sidebar row.
    private func labelled(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    @MainActor
    func testSwitchingToEnglishAndBack() {
        // Starts in Dutch.
        XCTAssertTrue(labelled("Video's").waitForExistence(timeout: 5), "The library isn't in Dutch")

        app.typeKey(",", modifierFlags: .command)
        let picker = app.descendants(matching: .any)["settings.language"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "No language picker in Settings › Interface")
        XCTAssertTrue(labelled("Profielen").exists, "Settings isn't in Dutch")

        picker.click()
        let english = app.buttons["English"].firstMatch
        XCTAssertTrue(english.waitForExistence(timeout: 2))
        english.click()

        // Settings and the library change at once.
        XCTAssertTrue(labelled("Profiles").waitForExistence(timeout: 2), "Settings didn't switch to English")
        XCTAssertTrue(labelled("Videos").waitForExistence(timeout: 2), "The library didn't switch to English")
        XCTAssertFalse(labelled("Profielen").exists)

        picker.click()
        let dutch = app.buttons["Nederlands"].firstMatch
        XCTAssertTrue(dutch.waitForExistence(timeout: 2))
        dutch.click()
        XCTAssertTrue(labelled("Profielen").waitForExistence(timeout: 2), "Settings didn't switch back to Dutch")
    }
}
