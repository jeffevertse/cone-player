import AppKit
import AVFoundation
import XCTest

/// Favorite and Add Audio Track, from the Figma's right-click menus.
final class MenuItemsUITests: XCTestCase {
    private var app: XCUIApplication!
    private var folder: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        folder = FileManager.default.temporaryDirectory.appending(path: "ConePlayerUITests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A silent WAV, away from the video and named differently, so VLC wouldn't find it by itself.
        let audio = folder.appending(path: "elsewhere-dub.wav")
        try Self.silentWAV(seconds: 30).write(to: audio)
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-AppleLanguages", "(en)", "-ApplePersistenceIgnoreState", "YES", "-controlsAutoHide", "Never"]
        app.launchEnvironment["UITestAudioFile"] = audio.path
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
        try? FileManager.default.removeItem(at: folder)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// 8 kHz mono 16-bit silence.
    private static func silentWAV(seconds: Int) -> Data {
        let samples = 8000 * seconds
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(8000)); append(UInt32(16000)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }

    /// A silent, grey 30-second H.264 video with no audio track, at 25 fps.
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

    /// The tracks the control bar's Audio Track menu lists.
    @MainActor private func audioTracks() -> [String] {
        let button = element("controlbar.Audio Track")
        XCTAssertTrue(button.waitForExistence(timeout: 3))
        button.click()
        let titles = button.menuItems.allElementsBoundByIndex.map { $0.title }
        app.typeKey(.escape, modifierFlags: [])
        return titles.filter { !["No Audio Tracks", "Add Audio Track…", ""].contains($0) }
    }

    @MainActor
    func testFavoriteShowsOnHomeAndAddedAudioPlays() async throws {
        XCTAssertTrue(element("home.welcome").waitForExistence(timeout: 10))
        let video = try await greyVideo()
        open([video])
        XCTAssertTrue(element("controlbar").waitForExistence(timeout: 10))
        sleep(2)

        // Add Audio Track… from the Audio Track menu: the silent video gets a track.
        XCTAssertEqual(audioTracks(), [], "The test video already has audio")
        let menu = element("controlbar.Audio Track")
        menu.click()
        menu.menuItems["Add Audio Track…"].click()
        var tracks: [String] = []
        for _ in 0..<10 {
            tracks = audioTracks()
            if !tracks.isEmpty { break }
            sleep(1)
        }
        XCTAssertEqual(tracks.count, 1, "The added audio file isn't a track")

        // Favorite, from the player's right-click menu.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).rightClick()
        app.menuItems["Add to Favorites"].click()
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).rightClick()
        XCTAssertTrue(app.menuItems["Remove from Favorites"].waitForExistence(timeout: 2), "Not marked as a favorite")
        app.typeKey(.escape, modifierFlags: [])

        // Stop: Home lists it under Favorites.
        app.menuBars.menuBarItems["Playback"].click()
        app.menuBars.menuItems["Stop"].click()
        XCTAssertTrue(element("home.favorites").waitForExistence(timeout: 5), "No Favorites on Home")

        // Played again, the added audio track is loaded again.
        open([video])
        XCTAssertTrue(element("controlbar").waitForExistence(timeout: 10))
        tracks = []
        for _ in 0..<10 {
            tracks = audioTracks()
            if !tracks.isEmpty { break }
            sleep(1)
        }
        XCTAssertEqual(tracks.count, 1, "The audio track wasn't loaded when the video played again")
    }

    @MainActor
    func testExportPlaylistSavesAnM3U() throws {
        // Relaunch with a playlist of two files (they needn't exist to be exported).
        app.terminate()
        let playlist = #"[{"id":"6B1C4C8E-6B1F-4B57-9E43-2B7A3F1D0C11","name":"Road Trip","files":[{"path":"/Music/One.mp3"},{"path":"/Music/Two.flac"}]}]"#
        let hex = Data(playlist.utf8).map { String(format: "%02x", $0) }.joined()
        app.launchArguments += ["-playlists", "<\(hex)>"]
        app.launch()

        element("sidebar.Playlists").click()
        let row = element("playlist.Road Trip")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.rightClick()
        app.menuItems["Export Playlist…"].click()

        // The save panel draws in another process, out of XCUITest's sight: use the keyboard.
        // ⇧⌘G and the test's folder, then Return to save there.
        sleep(2)
        app.typeKey("g", modifierFlags: [.command, .shift])
        sleep(1)
        app.typeText(folder.path + "\r")
        sleep(1)
        app.typeKey(.return, modifierFlags: [])

        let file = folder.appending(path: "Road Trip.m3u8")
        for _ in 0..<10 where !FileManager.default.fileExists(atPath: file.path) { sleep(1) }
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(text, "#EXTM3U\n#PLAYLIST:Road Trip\n#EXTINF:-1,One\n/Music/One.mp3\n#EXTINF:-1,Two\n/Music/Two.flac\n")
    }
}
