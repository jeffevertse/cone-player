import AppKit
import AVFoundation
import XCTest

/// The top bar and control bar hide while a video plays and the pointer rests.
final class HideControlsUITests: XCTestCase {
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

    private func wait(for identifiers: [String], toExist exists: Bool, timeout: TimeInterval, _ description: String) {
        let expectations = identifiers.map {
            XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == %@", NSNumber(value: exists)), object: element($0))
        }
        XCTAssertEqual(XCTWaiter.wait(for: expectations, timeout: timeout), .completed, description)
    }

    @MainActor
    func testControlsHideWhileWatchingAndComeBackOnPointerMove() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let video = try await greyVideo()
        open([video])
        XCTAssertTrue(element("controlbar").waitForExistence(timeout: 10))

        // Not touching the pointer: both bars go after the 3-second default.
        wait(for: ["controlbar", "topbar"], toExist: false, timeout: 10, "Controls didn't hide")

        // Moving the pointer over the video brings them back.
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).hover()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).hover()
        wait(for: ["controlbar", "topbar"], toExist: true, timeout: 3, "Controls didn't come back")

        // Paused, they stay.
        app.menuBars.menuBarItems["Playback"].click()
        app.menuBars.menuItems["Pause"].click()
        sleep(5)
        XCTAssertTrue(element("controlbar").exists, "Controls hid while paused")
    }
}
