import Foundation
import Testing
@testable import ConePlayer

struct SubtitleMatcherTests {
    private func urls(_ names: [String]) -> [URL] { names.map { URL(fileURLWithPath: "/tmp/ConePlayerTests/subs/\($0)") } }

    @Test func sameNameWinsOverTaggedAndEpisode() {
        let videos = urls(["The_Wand_S01E01.mp4"])
        let subs = urls(["The_Wand_S01E01.en.srt", "The_Wand_S01E01.srt", "Other S01E01.srt"])
        let match = SubtitleMatcher.match(videos: videos, subtitles: subs)
        #expect(match[videos[0]]?.lastPathComponent == "The_Wand_S01E01.srt")
    }

    @Test func matchesTaggedNamesAndEpisodes() {
        let videos = urls(["Movie.mkv", "Show.S01E02.1080p.mkv", "Unrelated.mp4"])
        let subs = urls(["Movie_English.srt", "show s1e2.ass", "Notes.srt"])
        let match = SubtitleMatcher.match(videos: videos, subtitles: subs)
        #expect(match[videos[0]]?.lastPathComponent == "Movie_English.srt")
        #expect(match[videos[1]]?.lastPathComponent == "show s1e2.ass")
        #expect(match[videos[2]] == nil)
    }

    @Test func eachFileIsUsedOnce() {
        let videos = urls(["A S01E01.mp4", "B S01E01.mp4"])
        let subs = urls(["S01E01.srt"])
        #expect(SubtitleMatcher.match(videos: videos, subtitles: subs).count == 1)
    }

    @Test func prefersTheChosenLanguage() {
        let videos = urls(["Movie.mp4"])
        let subs = urls(["Movie.Spanish.srt", "Movie.English.srt", "Movie.de.srt"])
        #expect(SubtitleMatcher.match(videos: videos, subtitles: subs, preferredLanguage: "en")[videos[0]]?.lastPathComponent == "Movie.English.srt")
        #expect(SubtitleMatcher.match(videos: videos, subtitles: subs, preferredLanguage: "de")[videos[0]]?.lastPathComponent == "Movie.de.srt")
    }

    @Test func readsEpisodeCodes() {
        #expect(SubtitleMatcher.episode(in: "show.s1e2") == "s01e02")
        #expect(SubtitleMatcher.episode(in: "the_wand_s01e15") == "s01e15")
        #expect(SubtitleMatcher.episode(in: "season one") == nil)
    }

    @Test func knowsSubtitleFiles() {
        #expect(SubtitleMatcher.isSubtitle(URL(fileURLWithPath: "/a/b.SRT")))
        #expect(!SubtitleMatcher.isSubtitle(URL(fileURLWithPath: "/a/b.mp4")))
    }
}

@MainActor
struct SubtitleStoreTests {
    @Test func attachesSavesAndRemoves() {
        let defaults = TemporaryDefaults()
        let store = SubtitleStore(defaults: defaults.defaults)
        let video = MediaItem(url: testFileURL("movie.mp4"))!
        let other = MediaItem(url: testFileURL("other.mp4"))!
        let en = testFileURL("movie.en.srt"), nl = testFileURL("movie.nl.srt")
        store.set([en], for: video)
        store.add([video: nl, other: en])
        store.add([video: nl])
        #expect(store.subtitles(for: video).map(\.path) == [en.path, nl.path])
        #expect(SubtitleStore(defaults: defaults.defaults).subtitles(for: other).map(\.path) == [en.path])
        store.set([], for: video)
        #expect(store.subtitles(for: video).isEmpty)
    }
}
