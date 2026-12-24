import AppKit
import Observation
import UniformTypeIdentifiers

/// Audio files the user added to videos with Add Audio Track… (a dub, a commentary), loaded
/// as extra audio tracks each time the video plays. Saved as bookmarks, like subtitles.
@MainActor
@Observable
final class AudioTrackStore {
    private(set) var attached: [String: [FileReference]] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "attachedAudioTracks"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([String: [FileReference]].self, from: data) {
            attached = saved
        }
    }

    func tracks(for item: MediaItem) -> [FileReference] {
        attached[item.key] ?? []
    }

    /// Adds files to the video's audio tracks, skipping ones it already has; returns those added.
    @discardableResult
    func add(_ urls: [URL], to item: MediaItem) -> [URL] {
        var list = attached[item.key] ?? []
        let added = urls.filter { url in !list.contains { $0.path == url.path } }
        list += added.map(FileReference.init(url:))
        attached[item.key] = list.isEmpty ? nil : list
        save()
        return added
    }

    func removeAll(from item: MediaItem) {
        attached[item.key] = nil
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(attached) {
            defaults.set(data, forKey: Self.key)
        }
    }

    /// Audio files VLC can play alongside a video.
    static let contentTypes: [UTType] = [.audio] + ["mka", "ac3", "eac3", "dts", "opus", "flac", "ogg"]
        .compactMap { UTType(filenameExtension: $0) }

    /// Asks for audio files and adds them to `item`, and to playback if it's playing.
    func chooseFiles(for item: MediaItem, player: PlayerController) {
        // UI tests can't drive the Open panel, which runs outside the app: they name a file.
        if UITesting.isEnabled, let path = ProcessInfo.processInfo.environment["UITestAudioFile"] {
            let added = add([URL(fileURLWithPath: path)], to: item)
            if item == player.current { player.addAudioTracks(added) }
            return
        }
        let panel = NSOpenPanel()
        panel.title = L("Add Audio Track")
        panel.message = L("Choose audio files to play with “\(item.title)”, such as another language or a commentary.")
        panel.prompt = L("Add")
        panel.allowedContentTypes = Self.contentTypes
        panel.allowsMultipleSelection = true
        panel.directoryURL = item.url.isFileURL ? item.url.deletingLastPathComponent() : nil
        panel.begin { [weak self] response in
            guard response == .OK, let self else { return }
            let added = self.add(panel.urls, to: item)
            if item == player.current { player.addAudioTracks(added) }
        }
    }
}
