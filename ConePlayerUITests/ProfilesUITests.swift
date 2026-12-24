import XCTest

/// Profiles: File › Profile makes and switches profiles, each with its own settings, and
/// Settings › Profiles switches and deletes them.
final class ProfilesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Opens File › Profile (…) and returns that submenu's item.
    private func profileMenu(_ name: String) -> XCUIElement {
        app.menuBars.menuBarItems["File"].click()
        let menu = app.menuBars.menuItems["Profile (\(name))"]
        XCTAssertTrue(menu.waitForExistence(timeout: 2), "No File › Profile (\(name))")
        menu.hover()
        return menu
    }

    /// The Playback menu's Jump Forward item names the current profile's jump interval.
    private func jumpForwardTitle() -> String {
        app.menuBars.menuBarItems["Playback"].click()
        defer { app.typeKey(.escape, modifierFlags: []) }
        return app.menuBars.menuItems.matching(NSPredicate(format: "title BEGINSWITH 'Jump Forward'")).firstMatch.title
    }

    @MainActor
    func testProfilesKeepTheirOwnSettings() {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        XCTAssertEqual(jumpForwardTitle(), "Jump Forward 10s")

        // File › Profile (Default) › New Profile… makes "Movies" and switches to it.
        let menu = profileMenu("Default")
        let newProfile = menu.menus.menuItems["New Profile…"]
        XCTAssertTrue(newProfile.waitForExistence(timeout: 2))
        newProfile.click()
        let name = element("profile.name")
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.typeText("Movies")
        element("profile.create").click()
        XCTAssertFalse(name.waitForExistence(timeout: 1))
        let moviesMenu = profileMenu("Movies")
        moviesMenu.typeKey(.escape, modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])

        // In Movies, jump 30 seconds.
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(element("settings.title").waitForExistence(timeout: 5))
        element("settings.Playback").click()
        app.buttons["30s"].firstMatch.click()
        XCTAssertEqual(jumpForwardTitle(), "Jump Forward 30s")

        // Settings › Profiles: back to Default, which still jumps 10 seconds.
        element("settings.Profiles").click()
        XCTAssertTrue(element("profiles.row.Movies").waitForExistence(timeout: 3))
        element("profiles.switch.Default").click()
        XCTAssertEqual(jumpForwardTitle(), "Jump Forward 10s")
        XCTAssertFalse(element("profiles.delete.Default").isEnabled, "The current profile can be deleted")

        // File › Profile › Movies switches back.
        let defaultMenu = profileMenu("Default")
        let movies = defaultMenu.menus.menuItems["Movies"]
        XCTAssertTrue(movies.waitForExistence(timeout: 2))
        movies.click()
        XCTAssertEqual(jumpForwardTitle(), "Jump Forward 30s")

        // Delete Movies from Settings, after switching away from it.
        element("profiles.switch.Default").click()
        element("profiles.delete.Movies").click()
        let confirm = app.buttons["Delete Profile"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.click()
        XCTAssertFalse(element("profiles.row.Movies").waitForExistence(timeout: 2), "Movies wasn't deleted")
        XCTAssertEqual(jumpForwardTitle(), "Jump Forward 10s")
    }
}
