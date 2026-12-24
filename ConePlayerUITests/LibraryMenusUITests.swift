import AppKit
import XCTest

/// The library's sort menu, a file's right-click menu and the Properties sheet.
final class LibraryMenusUITests: XCTestCase {
    private var app: XCUIApplication!
    private var folder: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        folder = FileManager.default.temporaryDirectory.appending(path: "ConePlayerUITests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        app.terminate()
        try? FileManager.default.removeItem(at: folder)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// A silent three-second WAV: long enough for the app to see it start, so it moves on
    /// to the next file when it ends.
    private func silentAudio(_ name: String) throws -> URL {
        let rate: UInt32 = 8_000, samples = rate * 3
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(rate); append(rate * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples * 2))
        data.append(Data(count: Int(samples * 2)))
        let url = folder.appending(path: "\(name).wav")
        try data.write(to: url)
        return url
    }

    /// Opens files with the app under test, addressed by its path.
    private func open(_ urls: [URL]) {
        let products = Bundle(for: Self.self).bundleURL
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let opened = expectation(description: "opened")
        NSWorkspace.shared.open(urls, withApplicationAt: products.appending(path: "ConePlayer.app"),
                                configuration: NSWorkspace.OpenConfiguration()) { _, error in
            XCTAssertNil(error)
            opened.fulfill()
        }
        wait(for: [opened], timeout: 10)
    }

    /// File names in the library, in reading order.
    private func shownFiles() -> [String] {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Play '")).allElementsBoundByIndex
            .filter { $0.isHittable }
            .sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
            .map { String($0.label.dropFirst("Play ".count)) }
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSortMenuFileMenuAndProperties() throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let files = try ["bravo", "alpha", "charlie"].map(silentAudio)
        open(files)

        // The files play one after another, which puts them in Recent, most
        // recent first: charlie, alpha, bravo.
        sleep(11)
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Show Library"].click()
        element("sidebar.Recent").click()
        let recentOrder = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.shownFiles().count == 3 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [recentOrder], timeout: 10), .completed, "Recent shows \(shownFiles())")
        XCTAssertEqual(shownFiles(), ["charlie", "alpha", "bravo"])

        // The sort menu: Recent's own order, the common orders and the music tags.
        app.descendants(matching: .any)["Sort"].firstMatch.click()
        for title in ["Recently Played", "Unwatched First", "Newest First", "Title A–Z", "Artist A–Z",
                      "Track Number Ascending", "Disc Number Descending", "Location Descending"] {
            XCTAssertTrue(app.menuItems[title].waitForExistence(timeout: 5), "No \(title) in the sort menu")
        }
        attachScreen("Sort menu")
        app.menuItems["Title Z–A"].click()
        XCTAssertEqual(shownFiles(), ["charlie", "bravo", "alpha"])

        // A file's right-click menu.
        app.buttons["Play alpha"].rightClick()
        for title in ["Play", "Add to Queue", "Add to Playlist", "Show in Finder", "Properties…", "Remove from Recent"] {
            XCTAssertTrue(app.menuItems[title].waitForExistence(timeout: 5), "No \(title) in the file menu")
        }
        let watched = app.menuItems["Mark as Watched"].exists || app.menuItems["Mark as Unwatched"].exists
        XCTAssertTrue(watched, "No Mark as Watched/Unwatched")
        XCTAssertFalse(app.menuItems["Go to Folder"].exists, "Go to Folder for a file that isn't in the library")
        attachScreen("File menu")

        // Properties.
        app.menuItems["Properties…"].click()
        let done = element("properties.done")
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Location"].exists)
        let path = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", files[1].path, files[1].path))
        XCTAssertTrue(path.firstMatch.exists, "No path for alpha")
        let length = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.app.staticTexts["Length"].exists }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [length], timeout: 5), .completed, "No length")
        attachScreen("Properties")
        done.click()
        XCTAssertFalse(done.waitForExistence(timeout: 1))
    }
}
