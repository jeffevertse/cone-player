import AppKit
import XCTest

/// Opening files while the app runs, and the top bar in full screen.
final class OpenAndFullScreenUITests: XCTestCase {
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

    /// A silent two-second WAV, so playing it makes no sound.
    private func silentAudio(_ name: String) throws -> URL {
        let rate: UInt32 = 8_000, samples = rate * 2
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

    /// Opens files with the app under test, as Finder does. It addresses that copy by its
    /// path, never by bundle ID, which could pick an installed copy instead.
    private func open(_ urls: [URL]) {
        let products = Bundle(for: Self.self).bundleURL
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let appURL = products.appending(path: "ConePlayer.app")
        XCTAssertTrue(FileManager.default.fileExists(atPath: appURL.path), "No app at \(appURL.path)")
        let opened = expectation(description: "opened")
        NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            XCTAssertNil(error)
            opened.fulfill()
        }
        wait(for: [opened], timeout: 10)
    }

    private func waitForTitle(_ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let title = element("topbar.title")
        let predicate = NSPredicate { _, _ in (title.value as? String ?? title.label) == expected }
        let found = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: 10), .completed,
                       "Title is \(title.value as? String ?? title.label), not \(expected)", file: file, line: line)
    }

    @MainActor
    func testOpeningFilesWhileRunningUsesTheOneWindow() throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let first = try silentAudio("first"), second = try silentAudio("second"), third = try silentAudio("third")

        // Several files at once: the first plays, the rest are queued.
        open([first, second])
        waitForTitle("first")
        XCTAssertEqual(app.windows.count, 1)
        app.menuBars.menuBarItems["Playback"].click()
        app.menuBars.menuItems["Next"].click()
        waitForTitle("second")

        // Another file later replaces it in the same window.
        open([third])
        waitForTitle("third")
        XCTAssertEqual(app.windows.count, 1)

        // With the window closed the app keeps running, and opening a file brings it back.
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
        open([first])
        waitForTitle("first")
        XCTAssertEqual(app.windows.count, 1)
    }

    /// The library's header strip, like Settings', keeps its row centred in a window and
    /// in full screen.
    @MainActor
    func testLibraryHeaderInAWindowAndFullScreen() {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let header = element("library.header"), button = element("topbar.fullScreen")
        XCTAssertTrue(header.exists && button.exists)
        // The row is centred in the 50pt strip at the top of the window.
        let window = app.windows.firstMatch
        XCTAssertEqual(header.frame.midY - window.frame.minY, 25, accuracy: 1)
        XCTAssertEqual(button.frame.midY, header.frame.midY, accuracy: 1)
        XCTAssertEqual(button.label, "Enter Full Screen")

        button.click()
        XCTAssertTrue(waitForLabel(button, "Exit Full Screen"))
        waitForFullScreenAnimation()
        XCTAssertEqual(header.frame.midY - window.frame.minY, 25, accuracy: 1)
        XCTAssertEqual(button.frame.midY, header.frame.midY, accuracy: 1)

        button.click()
        XCTAssertTrue(waitForLabel(button, "Enter Full Screen"))
        waitForFullScreenAnimation()
        XCTAssertEqual(button.frame.midY, header.frame.midY, accuracy: 1)
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String) -> Bool {
        let predicate = NSPredicate(format: "label == %@", label)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 10) == .completed
    }

    private func waitForFullScreenAnimation() {
        _ = XCTWaiter.wait(for: [expectation(description: "animation")], timeout: 2)
    }
}
