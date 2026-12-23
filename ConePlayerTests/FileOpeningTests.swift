import AppKit
import Foundation
import Testing
@testable import ConePlayer

/// Files opened from Finder or the Dock go through the app delegate to the one window.
@MainActor
struct FileOpeningTests {
    @Test func filesOpenedBeforeTheWindowExistsWaitForIt() {
        let delegate = AppDelegate()
        let first = [testFileURL("a.mp4"), testFileURL("b.mkv")]
        let second = [testFileURL("c.mp3")]
        delegate.application(NSApplication.shared, open: first)
        delegate.application(NSApplication.shared, open: second)

        var received: [[URL]] = []
        delegate.handler = { received.append($0) }
        // Everything that arrived during launch, at once and in order, so the first
        // file plays and the rest are queued.
        #expect(received == [first + second])
    }

    @Test func filesOpenedLaterGoStraightToTheWindow() {
        let delegate = AppDelegate()
        var received: [[URL]] = []
        delegate.handler = { received.append($0) }
        #expect(received.isEmpty)

        let urls = [testFileURL("a.mp4"), testFileURL("b.mp4")]
        let later = [testFileURL("c.mp4")]
        delegate.application(NSApplication.shared, open: urls)
        delegate.application(NSApplication.shared, open: later)
        #expect(received == [urls, later])
    }

    @Test func keepsRunningWhenTheWindowCloses() {
        #expect(AppDelegate().applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared) == false)
    }
}

/// The duration comes from VLC's length event, not from polling the media, which could
/// hang with VLCKit 4's beta when the media changed.
@MainActor
struct PlayerLengthTests {
    private func makePlayer(_ defaults: TemporaryDefaults) -> PlayerController {
        PlayerController(settings: SettingsStore(defaults: defaults.defaults),
                         history: PlaybackHistory(defaults: defaults.defaults))
    }

    /// A file that can't be read, so `play` sets the item without starting VLC playback.
    private func missingItem(_ name: String) -> MediaItem {
        MediaItem(url: testFileURL(name))!
    }

    @Test func ignoresLengthWithNothingPlaying() {
        let defaults = TemporaryDefaults()
        let player = makePlayer(defaults)
        player.lengthChanged(20_000)
        #expect(player.duration == .zero)
    }

    @Test func takesTheLengthFromVLC() {
        let defaults = TemporaryDefaults()
        let player = makePlayer(defaults)
        player.play(missingItem("movie.mp4"))
        player.lengthChanged(20_000)
        #expect(player.duration == .seconds(20))
    }

    @Test func forgetsTheLengthWhenTheMediaChanges() {
        let defaults = TemporaryDefaults()
        let player = makePlayer(defaults)
        player.play(missingItem("first.mp4"))
        player.lengthChanged(20_000)
        player.play(missingItem("second.mp4"))
        #expect(player.duration == .zero)
    }
}
