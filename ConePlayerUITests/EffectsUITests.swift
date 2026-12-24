import AppKit
import AVFoundation
import XCTest

/// Video effects are VLC filters read when VLC starts: turning one on while a video
/// plays restarts VLC with the filter, and the video continues.
final class EffectsUITests: XCTestCase {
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
        app.launchArguments = ["-UITesting", "YES", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
        try? FileManager.default.removeItem(at: folder)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// A silent, grey 30-second H.264 video, made here so the test needs no media files.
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
        for second in 0...30 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(10)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &buffer)
            let frame = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(frame, [])
            memset(CVPixelBufferGetBaseAddress(frame), 0x60, CVPixelBufferGetDataSize(frame))
            CVPixelBufferUnlockBaseAddress(frame, [])
            adaptor.append(frame, withPresentationTime: CMTime(value: CMTimeValue(second), timescale: 1))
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

    @MainActor
    func testNegateRestartsVLCWithTheFilter() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let video = try await greyVideo()
        open([video])
        XCTAssertTrue(element("controlbar").waitForExistence(timeout: 10))
        sleep(2)
        app.typeKey(",", modifierFlags: .command)
        element("settings.Video").click()
        let negate = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Negate colors'")).firstMatch
        XCTAssertTrue(negate.waitForExistence(timeout: 5))
        negate.click()
        app.typeKey("w", modifierFlags: .command)

        // The new VLC instance picks up where the old one was, still playing.
        // (Screenshots here leave out VLC's video layer, so the picture itself
        // can't be checked from a UI test.)
        sleep(3)
        XCTAssertTrue(element("controlbar").exists, "The video stopped instead of continuing")
        app.menuBars.menuBarItems["Playback"].click()
        XCTAssertTrue(app.menuBars.menuItems["Pause"].exists, "The video isn't playing after the restart")
        app.typeKey(.escape, modifierFlags: [])
        if let hold = ProcessInfo.processInfo.environment["HOLD_SECONDS"].flatMap(UInt32.init) { sleep(hold) }
    }
}
