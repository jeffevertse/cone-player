import AppKit
import XCTest

/// Changing a shortcut in Settings › Controls, then using it.
final class ShortcutsUITests: XCTestCase {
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

    /// A silent three-second WAV.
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

    /// An element's label and value together, however SwiftUI split them.
    private func text(of identifier: String) -> String {
        let found = element(identifier)
        return [found.label, found.value as? String ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func waitForTitle(_ expected: String) {
        let title = element("topbar.title")
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: 10), .completed,
                       "Title is \(title.value as? String ?? title.label), not \(expected)")
    }

    @MainActor
    func testNextCanBeASingleKey() throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))

        // Settings › Controls › Edit Keyboard Shortcuts: record N for Next, then save.
        app.typeKey(",", modifierFlags: .command)
        element("settings.Controls").click()
        XCTAssertTrue(text(of: "shortcut.next").contains("⌥⌘→"), text(of: "shortcut.next"))
        element("shortcuts.edit").click()
        let field = element("shortcut.edit.next")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        app.typeKey("n", modifierFlags: [])
        XCTAssertEqual(field.value as? String, "N")
        // F is Toggle Full Screen's; taking it for Next leaves full screen with none.
        field.click()
        app.typeKey("f", modifierFlags: [])
        XCTAssertTrue((element("shortcuts.note").value as? String ?? "").contains("Toggle Full Screen"))
        field.click()
        app.typeKey("n", modifierFlags: [])
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Shortcuts editor"
        shot.lifetime = .keepAlways
        add(shot)
        element("shortcuts.save").click()
        XCTAssertTrue(text(of: "shortcut.next").hasSuffix("N"), text(of: "shortcut.next"))
        XCTAssertTrue(text(of: "shortcut.toggleFullScreen").hasSuffix("None"), text(of: "shortcut.toggleFullScreen"))
        app.typeKey("w", modifierFlags: .command)

        // N in the player now plays the next file; ⌥⌘→ no longer does.
        let files = try ["first", "second", "third"].map(silentAudio)
        open(files)
        waitForTitle("first")
        app.typeKey(.rightArrow, modifierFlags: [.command, .option])
        sleep(1)
        XCTAssertEqual(element("topbar.title").value as? String, "first")
        app.typeKey("n", modifierFlags: [])
        waitForTitle("second")
    }
}
