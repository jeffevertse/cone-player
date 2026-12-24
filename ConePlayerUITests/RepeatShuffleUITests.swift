import AppKit
import AVFoundation
import XCTest

/// Repeat and Shuffle: the control bar's buttons, the Playback menu, and what plays when an
/// item finishes.
final class RepeatShuffleUITests: XCTestCase {
    private var app: XCUIApplication!
    private var folder: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        folder = FileManager.default.temporaryDirectory.appending(path: "ConePlayerUITests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        app = XCUIApplication()
        // Repeat, Shuffle and the title on the left of the bar; the bar never hides.
        let layout = #"{"style":"One Row","leading":["repeatMode","shuffle","title"],"center":["previous","playPause","next"],"trailing":["queue"]}"#
        let hex = Data(layout.utf8).map { String(format: "%02x", $0) }.joined()
        app.launchArguments = [
            "-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES",
            "-controlBarLayout", "<\(hex)>", "-controlsAutoHide", "Never",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
        try? FileManager.default.removeItem(at: folder)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// A silent grey H.264 video of `seconds` at 25 fps.
    @MainActor private func video(_ name: String, seconds: Int) async throws -> URL {
        let url = folder.appending(path: "\(name).mp4")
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
        for frameIndex in 0...(seconds * 25) {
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

    private var bar: XCUIElement { element("controlbar") }
    /// On macOS a text element's words are its value, not its label.
    private var title: String { element("controlbar.title").value as? String ?? "" }

    /// Waits until the bar's title is `name`.
    private func waitForTitle(_ name: String, timeout: TimeInterval, _ message: String) {
        let predicate = NSPredicate(format: "value == %@", name)
        let found = expectation(for: predicate, evaluatedWith: element("controlbar.title"))
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: timeout), .completed, "\(message) (title: \(title))")
    }

    /// Whether the Playback menu offers Pause, i.e. something is playing.
    private var isPlaying: Bool {
        app.menuBars.menuBarItems["Playback"].click()
        defer { app.typeKey(.escape, modifierFlags: []) }
        return app.menuBars.menuItems["Pause"].exists
    }

    @MainActor
    func testRepeatOneReplaysAndRepeatAllGoesRound() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let first = try await video("first", seconds: 4)
        let second = try await video("second", seconds: 4)
        open([first, second])
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        waitForTitle("first", timeout: 5, "The first video didn't start")

        // The button steps Off → All → One.
        let repeatButton = element("controlbar.Repeat")
        XCTAssertEqual(repeatButton.label, "Repeat: Off")
        repeatButton.click()
        XCTAssertEqual(repeatButton.label, "Repeat: All")
        repeatButton.click()
        XCTAssertEqual(repeatButton.label, "Repeat: One")

        // Repeat One: past the end, the first video plays again rather than the second.
        sleep(7)
        XCTAssertEqual(title, "first", "Repeat One moved on")
        XCTAssertTrue(isPlaying, "Repeat One stopped at the end")

        // Repeat All, from the Playback menu: after the second video it starts over.
        app.menuBars.menuBarItems["Playback"].click()
        let repeatMenu = app.menuBars.menuItems["Repeat"]
        repeatMenu.hover()
        let all = repeatMenu.menus.menuItems["All"]
        XCTAssertTrue(all.waitForExistence(timeout: 2), "No All in the Repeat menu: \(repeatMenu.debugDescription)")
        all.click()
        XCTAssertEqual(repeatButton.label, "Repeat: All")
        waitForTitle("second", timeout: 8, "Repeat All didn't play the second video")
        XCTAssertTrue(bar.buttons["Next"].isEnabled, "Next is off on the last item with Repeat All")
        waitForTitle("first", timeout: 8, "Repeat All didn't go back to the first video")

        // Off again: ⌘L steps All → One → Off. At the end of the second video it stops.
        app.typeKey("l", modifierFlags: .command)
        XCTAssertEqual(repeatButton.label, "Repeat: One")
        app.typeKey("l", modifierFlags: .command)
        XCTAssertEqual(repeatButton.label, "Repeat: Off")
        waitForTitle("second", timeout: 8, "The second video didn't play")
        XCTAssertFalse(bar.buttons["Next"].isEnabled, "Next is on at the end of the queue")
        sleep(6)
        XCTAssertEqual(title, "second", "Playback went round with Repeat off")
        XCTAssertFalse(isPlaying, "Playback didn't stop at the end with Repeat off")
    }

    @MainActor
    func testShuffleKeepsTheCurrentItemAndPlaysTheRest() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        var videos: [URL] = []
        for index in 1...6 { videos.append(try await video("clip\(index)", seconds: 30)) }
        open(videos)
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        waitForTitle("clip1", timeout: 5, "The first clip didn't start")

        // The queue's own order, from the queue list (the rows are the files; skip the rest).
        let rows = app.popovers.firstMatch.buttons
        func queueList() -> [String] {
            bar.buttons["Queue"].click()
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3))
            let names = rows.allElementsBoundByIndex.map(\.label).filter { $0.hasSuffix(".mp4") }
            app.typeKey(.escape, modifierFlags: [])
            return names
        }
        let queueOrder = queueList()
        XCTAssertEqual(Set(queueOrder), Set((1...6).map { "clip\($0).mp4" }))

        let shuffle = element("controlbar.Shuffle")
        XCTAssertEqual(shuffle.label, "Shuffle: Off")
        // ⌥⌘S turns it on; the Playback menu shows it ticked.
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertEqual(shuffle.label, "Shuffle: On")
        XCTAssertEqual(title, "clip1", "Turning shuffle on changed what's playing")

        // The queue lists the play order: the current clip first, then the other five.
        let order = queueList()
        XCTAssertEqual(order.first, "clip1.mp4")
        XCTAssertEqual(Set(order), Set((1...6).map { "clip\($0).mp4" }))

        // Next follows that order.
        bar.buttons["Next"].click()
        waitForTitle(order[1].replacingOccurrences(of: ".mp4", with: ""), timeout: 5, "Next didn't follow the shuffled order")
        bar.buttons["Next"].click()
        waitForTitle(order[2].replacingOccurrences(of: ".mp4", with: ""), timeout: 5, "Next didn't follow the shuffled order")

        // Off again: the queue is back in its own order.
        shuffle.click()
        XCTAssertEqual(shuffle.label, "Shuffle: Off")
        XCTAssertEqual(queueList(), queueOrder)
    }

    /// Files of about a second used to stop instead of moving on: they could end between two
    /// looks at VLC, before the app had seen them play.
    @MainActor
    func testOneSecondFilesMoveOn() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        // Files open in no fixed order: whichever plays first, the other must follow.
        let names = ["a-short", "b-short", "c-short", "d-short"]
        var urls: [URL] = []
        for name in names { urls.append(try await video(name, seconds: 1)) }
        open(urls)
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        let started = expectation(for: NSPredicate(format: "value IN %@", names), evaluatedWith: element("controlbar.title"))
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 5), .completed, "Nothing started")
        // The queue list gives the order they play in.
        bar.buttons["Queue"].click()
        let rows = app.popovers.firstMatch.buttons
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3))
        let order = rows.allElementsBoundByIndex.map(\.label).filter { $0.hasSuffix(".mp4") }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(order.count, names.count)
        let last = order[names.count - 1].replacingOccurrences(of: ".mp4", with: "")
        waitForTitle(last, timeout: 12, "Playback stopped after the first one-second file (order: \(order))")
    }

    /// 8 kHz mono 16-bit silence.
    private static func silentWAV(seconds: Double) -> Data {
        let samples = Int(8000 * seconds)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(8000)); append(UInt32(16000)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }

    @MainActor
    func testShortAudioFilesMoveOn() throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let names = ["a-tone", "b-tone", "c-tone", "d-tone"]
        var urls: [URL] = []
        for name in names {
            let url = folder.appending(path: "\(name).wav")
            try Self.silentWAV(seconds: 1).write(to: url)
            urls.append(url)
        }
        open(urls)
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        bar.buttons["Queue"].click()
        let rows = app.popovers.firstMatch.buttons
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3))
        let order = rows.allElementsBoundByIndex.map(\.label).filter { $0.hasSuffix(".wav") }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(order.count, names.count)
        let last = order[names.count - 1].replacingOccurrences(of: ".wav", with: "")
        waitForTitle(last, timeout: 12, "Playback stopped before the last one-second audio file (order: \(order))")
    }
}
