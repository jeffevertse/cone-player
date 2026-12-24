import AppKit
import AVFoundation
import XCTest

/// Video effects are VLC filters read when VLC starts: turning one on while a video
/// plays restarts VLC with the filter, and the video continues, now negated.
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
        // The controls stay, so checking the bar after the restart doesn't race their hiding.
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES", "-controlsAutoHide", "Never"]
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

    /// The average brightness (0–255) of a small square in the middle of the player
    /// window, which the video fills.
    private func centreBrightness() -> Int {
        let window = app.windows.firstMatch
        guard let image = window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let square = image.cropping(to: CGRect(x: image.width / 2 - 20, y: image.height / 2 - 20, width: 40, height: 40))
        else { XCTFail("No screenshot of the player window"); return -1 }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .medium
        context?.draw(square, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / 3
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
        // The video is grey 0x60 (96); the window's centre shows it as about that.
        let before = centreBrightness()
        XCTAssert((70...130).contains(before), "Expected the grey video before Negate, got \(before)")
        app.typeKey(",", modifierFlags: .command)
        element("settings.Video").click()
        let negate = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Negate colors'")).firstMatch
        XCTAssertTrue(negate.waitForExistence(timeout: 5))
        negate.click()
        app.typeKey("w", modifierFlags: .command)

        // The new VLC instance picks up where the old one was, still playing,
        // and the grey turns into its negative: 255 - 96 = 159.
        sleep(3)
        XCTAssertTrue(element("controlbar").exists, "The video stopped instead of continuing")
        let after = centreBrightness()
        XCTAssert((130...200).contains(after), "Expected the negated grey after Negate, got \(after)")
        app.menuBars.menuBarItems["Playback"].click()
        XCTAssertTrue(app.menuBars.menuItems["Pause"].exists, "The video isn't playing after the restart")
        app.typeKey(.escape, modifierFlags: [])
        if let hold = ProcessInfo.processInfo.environment["HOLD_SECONDS"].flatMap(UInt32.init) { sleep(hold) }
    }
}
