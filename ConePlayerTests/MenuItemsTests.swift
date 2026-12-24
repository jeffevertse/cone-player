import Foundation
import Testing
@testable import ConePlayer

/// Favorite, Export Playlist and Add Audio Track, from the Figma's right-click menus.
@MainActor
struct FavoritesTests {
    @Test func togglesAndRemembersNewestFirst() throws {
        let temporary = TemporaryDefaults()
        let folder = UUID().uuidString
        let first = try #require(MediaItem(url: testFileURL("a.mp4", folder: folder)))
        let second = try #require(MediaItem(url: testFileURL("b.mp4", folder: folder)))
        let favorites = FavoritesStore(defaults: temporary.defaults)
        favorites.toggle(first)
        favorites.toggle(second)
        favorites.add(first)
        #expect(favorites.contains(first))
        #expect(favorites.references.map(\.path) == [second.key, first.key])

        let reloaded = FavoritesStore(defaults: temporary.defaults)
        #expect(reloaded.contains(second))
        reloaded.toggle(second)
        #expect(!reloaded.contains(second))
        #expect(FavoritesStore(defaults: temporary.defaults).references.map(\.path) == [first.key])
    }

    @Test func streamsCanBeFavorites() throws {
        let temporary = TemporaryDefaults()
        let stream = MediaItem(streamURL: try #require(URL(string: "https://example.com/live.m3u8")))
        let favorites = FavoritesStore(defaults: temporary.defaults)
        favorites.add(stream)
        #expect(favorites.contains(stream))
        #expect(favorites.items == [stream])
    }

    @Test func aFavoriteIsAControlBarItem() {
        #expect(ControlItem.allCases.contains(.favorite))
        #expect(!ControlBarLayout.standard.items.contains(.favorite))
    }
}

struct PlaylistExportTests {
    @Test func writesExtendedM3U() {
        let text = M3UDocument.m3u(name: "Road\nTrip", paths: [
            "/Users/me/Music/Song One.mp3",
            "/Volumes/Disk/Movies/Film.mkv",
            "https://radio.example.com/stream",
        ])
        #expect(text == """
        #EXTM3U
        #PLAYLIST:Road Trip
        #EXTINF:-1,Song One
        /Users/me/Music/Song One.mp3
        #EXTINF:-1,Film
        /Volumes/Disk/Movies/Film.mkv
        #EXTINF:-1,stream
        https://radio.example.com/stream

        """)
    }

    @Test func savesAsUTF8M3U8() throws {
        // macOS's M3U type takes both extensions; the save panel suggests "Name.m3u8".
        #expect(M3UDocument.m3u8.tags[.filenameExtension]?.contains("m3u8") == true)
        let document = M3UDocument(name: "Café", paths: ["/tmp/Été.mp3"])
        #expect(document.text.contains("#EXTINF:-1,Été\n/tmp/Été.mp3"))
    }
}

@MainActor
struct AudioTrackStoreTests {
    @Test func addsOncePerVideoAndRemembers() throws {
        let temporary = TemporaryDefaults()
        let folder = UUID().uuidString
        let video = try #require(MediaItem(url: testFileURL("Movie.mp4", folder: folder)))
        let other = try #require(MediaItem(url: testFileURL("Other.mp4", folder: folder)))
        let dub = testFileURL("Movie.nl.m4a", folder: folder)
        let commentary = testFileURL("Commentary.mp3", folder: folder)
        let store = AudioTrackStore(defaults: temporary.defaults)
        #expect(store.add([dub], to: video) == [dub])
        #expect(store.add([dub, commentary], to: video) == [commentary])
        #expect(store.tracks(for: other).isEmpty)

        let reloaded = AudioTrackStore(defaults: temporary.defaults)
        #expect(reloaded.tracks(for: video).map(\.path) == [dub.path, commentary.path])
        reloaded.removeAll(from: video)
        #expect(AudioTrackStore(defaults: temporary.defaults).tracks(for: video).isEmpty)
    }

    @Test func acceptsCommonAudioFiles() {
        for name in ["a.mp3", "a.m4a", "a.flac", "a.mka", "a.ac3", "a.wav"] {
            let type = UTTypeFor(name)
            #expect(AudioTrackStore.contentTypes.contains { type?.conforms(to: $0) == true }, "\(name)")
        }
    }
}

import UniformTypeIdentifiers
private func UTTypeFor(_ name: String) -> UTType? {
    UTType(filenameExtension: (name as NSString).pathExtension)
}
