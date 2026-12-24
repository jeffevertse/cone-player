import AppKit
import AVFoundation
import XCTest

/// Customize Control Bar: items added, moved and removed in the sheet show up in the player's
/// bar, in one or two rows, and stay after a relaunch.
final class CustomizeControlBarUITests: XCTestCase {
    private var app: XCUIApplication!
    private var folder: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        folder = FileManager.default.temporaryDirectory.appending(path: "ConePlayerUITests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // ATTACH: drive a debug copy started by hand (to read VLC's log), not a new one.
        if ProcessInfo.processInfo.environment["ATTACH"] != nil {
            app = XCUIApplication(bundleIdentifier: "com.jeffevertse.ConePlayer")
            app.activate()
            return
        }
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
        try? FileManager.default.removeItem(at: folder)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// A silent, grey 30-second H.264 video at 25 fps, made here so the test needs no media files.
    /// (At 1 fps VLC's decoder holds frames back for seconds, and the video stays black.)
    @MainActor private func greyVideo() async throws -> URL {
        let url = folder.appending(path: "grey.mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 180,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frameIndex in 0...750 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(10)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &buffer)
            let frame = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(frame, [])
            memset(CVPixelBufferGetBaseAddress(frame), 0x60, CVPixelBufferGetDataSize(frame))
            CVPixelBufferUnlockBaseAddress(frame, [])
            adaptor.append(frame, withPresentationTime: CMTime(value: CMTimeValue(frameIndex), timescale: 25))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, "\(String(describing: writer.error))")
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

    /// Pauses (so the bar stays visible) via the Playback menu.
    private func pause() {
        app.menuBars.menuBarItems["Playback"].click()
        let pause = app.menuBars.menuItems["Pause"]
        if pause.exists { pause.click() } else { app.typeKey(.escape, modifierFlags: []) }
    }

    private func customize() {
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Customize Control Bar…"].click()
        XCTAssertTrue(element("customize.palette").waitForExistence(timeout: 5))
    }

    private var bar: XCUIElement { element("controlbar") }

    @MainActor
    func testItemsAddedMovedAndRemovedShowInTheBar() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let video = try await greyVideo()
        open([video])
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        sleep(1)
        pause()
        XCTAssertFalse(bar.buttons["Stop"].exists, "Stop isn't in the standard bar")

        // Add Stop to the left and the title after it, both from the palette's menu.
        customize()
        element("customize.palette.stop").rightClick()
        app.menuItems["Add to Left"].click()
        element("customize.palette.title").rightClick()
        app.menuItems["Add to Left"].click()
        XCTAssertTrue(element("customize.bar.leading.1").exists)
        XCTAssertFalse(element("customize.palette.stop").exists, "Stop is still offered after adding it")
        // Remove Record; move the queue to the left.
        element("customize.bar.trailing.1").rightClick()
        app.menuItems["Remove"].click()
        XCTAssertTrue(element("customize.palette.record").exists, "Record didn't go back to the palette")
        element("customize.bar.trailing.3").rightClick()
        let moveTo = app.menuItems["Move To"]
        moveTo.click()
        moveTo.menuItems["Left"].click()
        // Dragging works too: Replay from the palette onto the centre group.
        let replay = element("customize.palette.replay")
        let from = replay.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let to = element("customize.zone.center").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        from.click(forDuration: 0.3, thenDragTo: to)
        XCTAssertFalse(replay.exists, "Dragging Replay into the bar didn't add it")
        // …and Previous from the bar back to the palette removes it.
        element("customize.bar.center.0").click(forDuration: 0.3, thenDragTo: element("customize.palette"))
        XCTAssertTrue(element("customize.palette.previous").waitForExistence(timeout: 2), "Dragging Previous out didn't remove it")
        element("customize.layout").radioButtons["Two Rows"].click()
        element("customize.save").click()
        XCTAssertFalse(element("customize.palette").waitForExistence(timeout: 1))

        let stop = bar.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 3), "Stop isn't in the bar after saving")
        XCTAssertTrue(element("controlbar.title").exists, "The title isn't in the bar")
        XCTAssertFalse(bar.buttons["Start Recording"].exists, "Record is still in the bar")
        XCTAssertTrue(bar.buttons["Replay"].exists, "The dragged Replay isn't in the bar")
        XCTAssertFalse(bar.buttons["Previous"].exists, "Previous is still in the bar")
        let queue = bar.buttons["Queue"]
        let play = bar.buttons["Play"]
        XCTAssertLessThan(queue.frame.minX, play.frame.minX, "The queue didn't move to the left group")
        XCTAssertLessThan(stop.frame.minX, element("controlbar.title").frame.minX)
        // Two rows: the buttons sit below the seek bar.
        let seekBar = bar.descendants(matching: .any).matching(NSPredicate(format: "label == 'Playback Position'")).firstMatch
        XCTAssertTrue(seekBar.exists)
        XCTAssertGreaterThan(play.frame.minY, seekBar.frame.maxY, "The seek bar isn't above the buttons")

        // Stays after a relaunch.
        app.terminate()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-UITestingKeep", "YES", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        open([video])
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        sleep(1)
        pause()
        XCTAssertTrue(bar.buttons["Stop"].waitForExistence(timeout: 3), "The layout wasn't kept")

        // Restore Default puts the original bar back.
        customize()
        element("customize.restore").click()
        element("customize.save").click()
        XCTAssertTrue(bar.buttons["Start Recording"].waitForExistence(timeout: 3))
        XCTAssertFalse(bar.buttons["Stop"].exists)
    }
}
