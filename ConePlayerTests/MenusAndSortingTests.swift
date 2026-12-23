import Foundation
import Testing
@testable import ConePlayer

/// The Figma's sort orders.
struct LibrarySortTests {
    private let folder = UUID().uuidString
    private func item(_ name: String) -> MediaItem { MediaItem(url: testFileURL(name, folder: folder))! }

    private func titles(_ sort: LibrarySort, _ items: [MediaItem],
                        watched: Set<String> = [], info: [String: MediaInfo] = [:]) -> [String] {
        sort.sorted(items, isWatched: { watched.contains($0.title) }, info: { info[$0.title] }).map(\.title)
    }

    @Test func titlesSortLikeFinder() {
        let items = ["Episode 10", "episode 2", "Épisode 1"].map { item("\($0).mp4") }
        #expect(titles(.titleAscending, items) == ["Épisode 1", "episode 2", "Episode 10"])
        #expect(titles(.titleDescending, items) == ["Episode 10", "episode 2", "Épisode 1"])
    }

    @Test func originalOrderIsKept() {
        let items = ["b", "c", "a"].map { item("\($0).mp4") }
        #expect(titles(.original, items) == ["b", "c", "a"])
    }

    @Test func unwatchedOrWatchedFirstKeepTitleOrderWithin() {
        let items = ["d", "b", "c", "a"].map { item("\($0).mp4") }
        #expect(titles(.unwatchedFirst, items, watched: ["a", "c"]) == ["b", "d", "a", "c"])
        #expect(titles(.watchedFirst, items, watched: ["a", "c"]) == ["a", "c", "b", "d"])
    }

    @Test func untaggedFilesGoLastEitherWay() {
        let items = ["x", "y", "z"].map { item("\($0).mp3") }
        let info = ["x": MediaInfo(artist: "Beta"), "z": MediaInfo(artist: "alpha")]
        #expect(titles(.artistAscending, items, info: info) == ["z", "x", "y"])
        #expect(titles(.artistDescending, items, info: info) == ["x", "z", "y"])
    }

    @Test func discsSortByTrackWithin() {
        let items = ["a", "b", "c", "d"].map { item("\($0).mp3") }
        let info = [
            "a": MediaInfo(trackNumber: 2, discNumber: 2),
            "b": MediaInfo(trackNumber: 1, discNumber: 2),
            "c": MediaInfo(trackNumber: 3, discNumber: 1),
            "d": MediaInfo(trackNumber: 1, discNumber: 1),
        ]
        #expect(titles(.discAscending, items, info: info) == ["d", "c", "b", "a"])
        #expect(titles(.trackDescending, items, info: info) == ["c", "a", "b", "d"])
    }

    @Test func locationSortsByFullPath() {
        let later = MediaItem(url: URL(fileURLWithPath: "/tmp/ConePlayerTests/b/a.mp4"))!
        let earlier = MediaItem(url: URL(fileURLWithPath: "/tmp/ConePlayerTests/a/z.mp4"))!
        #expect(LibrarySort.locationAscending.sorted([later, earlier], isWatched: { _ in false }, info: { _ in nil }) == [earlier, later])
    }

    @Test func menuOffersMusicTagsAndOriginalOrderOnlyWhereTheyApply() {
        let videos = LibrarySort.groups(includesOriginal: false, includesMusicTags: false).joined()
        #expect(!videos.contains(.original) && !videos.contains(.artistAscending))
        #expect(LibrarySort.groups(includesOriginal: true, includesMusicTags: true).joined().count == LibrarySort.allCases.count)
    }
}

/// Track and disc numbers as ID3 and iTunes store them.
struct TrackNumberTests {
    @Test func readsID3Text() {
        #expect(MediaInfoStore.trackNumber(fromText: "3/12") == 3)
        #expect(MediaInfoStore.trackNumber(fromText: " 7 ") == 7)
        #expect(MediaInfoStore.trackNumber(fromText: "0") == nil)
        #expect(MediaInfoStore.trackNumber(fromText: "A1") == nil)
    }

    @Test func readsITunesData() {
        #expect(MediaInfoStore.trackNumber(fromITunesData: Data([0, 0, 0, 5, 0, 12, 0, 0])) == 5)
        #expect(MediaInfoStore.trackNumber(fromITunesData: Data([0, 0, 1, 2, 0, 0])) == 258)
        #expect(MediaInfoStore.trackNumber(fromITunesData: Data([0, 0])) == nil)
    }
}

@MainActor
struct QueueAndWatchedTests {
    private func missingItem(_ name: String) -> MediaItem { MediaItem(url: testFileURL(name))! }

    @Test func addToQueueAppendsWithoutDuplicates() {
        let defaults = TemporaryDefaults()
        let player = PlayerController(settings: SettingsStore(defaults: defaults.defaults),
                                      history: PlaybackHistory(defaults: defaults.defaults))
        let a = missingItem("a.mp4"), b = missingItem("b.mp4"), c = missingItem("c.mp4")
        player.play(a, in: [a, b])
        player.addToQueue([b, c])
        #expect(player.queue == [a, b, c])
        #expect(player.current == a)
    }

    @Test func addToQueueWithNothingPlayingStartsTheFirst() {
        let defaults = TemporaryDefaults()
        let player = PlayerController(settings: SettingsStore(defaults: defaults.defaults),
                                      history: PlaybackHistory(defaults: defaults.defaults))
        let a = missingItem("a.mp4"), b = missingItem("b.mp4")
        player.addToQueue([a, b])
        #expect(player.current == a)
        #expect(player.queue == [a, b])
    }

    @Test func markUnwatchedKeepsTheItemInRecent() {
        let defaults = TemporaryDefaults()
        let history = PlaybackHistory(defaults: defaults.defaults)
        let item = missingItem("movie.mp4")
        history.markFinished(item)
        history.markUnwatched(item)
        let entry = try? #require(history.entry(for: item))
        #expect(entry?.isFinished == false)
        #expect(entry?.progress == 0)
    }
}

struct FolderLocationTests {
    @Test func findsTheFolderFromAFileInside() {
        let root = URL(fileURLWithPath: "/tmp/ConePlayerTests/Movies")
        let file = root.appending(path: "Shows/The Wand/S01/e1.mp4")
        let item = try? #require(MediaItem(url: file, root: root))
        let folder = Folder(name: "The Wand", path: ["Shows", "The Wand"], items: [item].compactMap { $0 })
        #expect(folder.url?.path == "/tmp/ConePlayerTests/Movies/Shows/The Wand")
    }

    @Test func findsAnAddedFolderFromItsName() {
        let root = URL(fileURLWithPath: "/tmp/ConePlayerTests/Downloads")
        let item = try? #require(MediaItem(url: root.appending(path: "Clips/a.mp4"), root: root)?.inFolder("Downloads"))
        let folder = Folder(name: "Downloads", path: ["Downloads"], items: [item].compactMap { $0 })
        #expect(folder.url?.path == "/tmp/ConePlayerTests/Downloads")
    }
}
