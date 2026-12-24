import AppKit
import AVFoundation
import XCTest

/// Add Subtitles for one file: attach a subtitle file from another folder, and it loads
/// now and each time the video plays.
final class SubtitlesUITests: XCTestCase {
    private var app: XCUIApplication!
    private var folder: URL!
    private var subtitleFolder: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        folder = FileManager.default.temporaryDirectory.appending(path: "ConePlayerUITests-\(UUID().uuidString)")
        // Away from the video and not named after it, so VLC wouldn't find it by itself.
        subtitleFolder = folder.appending(path: "elsewhere")
        try FileManager.default.createDirectory(at: subtitleFolder, withIntermediateDirectories: true)
        try "1\n00:00:00,000 --> 00:00:30,000\nHello from the test\n\n"
            .write(to: subtitleFolder.appending(path: "Captions.srt"), atomically: true, encoding: .utf8)
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment["UITestSubtitleFolder"] = subtitleFolder.path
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

    /// The control bar's Subtitles menu: how many tracks it lists besides Off.
    @MainActor private func subtitleTrackCount() -> Int {
        // The controls hide while a video plays and stay while it's paused.
        app.menuBars.menuBarItems["Playback"].click()
        let pause = app.menuBars.menuItems["Pause"]
        if pause.exists { pause.click() } else { app.typeKey(.escape, modifierFlags: []) }
        let button = element("controlbar.Subtitles")
        XCTAssertTrue(button.waitForExistence(timeout: 3))
        button.click()
        let items = button.menuItems.allElementsBoundByIndex.map { $0.title }
        app.typeKey(.escape, modifierFlags: [])
        return items.filter { !["Off", "No Subtitles Tracks", "No Subtitle Tracks", "Add Subtitle File…", ""].contains($0) }.count
    }

    @MainActor private func waitForTracks(_ description: String) {
        for _ in 0..<10 where subtitleTrackCount() == 0 { sleep(1) }
        XCTAssertGreaterThan(subtitleTrackCount(), 0, description)
    }

    @MainActor
    func testSubtitleFileIsAttachedAndRemembered() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let video = try await greyVideo()
        open([video])
        XCTAssertTrue(element("controlbar").waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertEqual(subtitleTrackCount(), 0, "VLC found a subtitle by itself, so this test proves nothing")

        // The Subtitles menu › Add Subtitle File…
        let menu = element("controlbar.Subtitles")
        menu.click()
        menu.menuItems["Add Subtitle File…"].click()
        element("subtitles.choose").click()
        let file = element("subtitles.file.Captions.srt")
        XCTAssertTrue(file.waitForExistence(timeout: 5))
        XCTAssertEqual(file.value as? Int, 1, "The chosen file isn't ticked")
        element("subtitles.save").click()

        // Loaded into what's playing now…
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Show Player"].click()
        waitForTracks("The subtitle wasn't added to the playing video")

        // …and again when the video is opened anew.
        app.menuBars.menuBarItems["Playback"].click()
        app.menuBars.menuItems["Stop"].click()
        open([video])
        XCTAssertTrue(element("controlbar").waitForExistence(timeout: 10))
        sleep(2)
        waitForTracks("The subtitle wasn't loaded when the video played again")
    }
}
