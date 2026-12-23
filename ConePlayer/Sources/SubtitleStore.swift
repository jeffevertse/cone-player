import Foundation
import Observation

/// Subtitle files the user attached to videos with Add Subtitles, loaded each time the
/// video plays. Saved as bookmarks, so files outside the library stay readable.
@MainActor
@Observable
final class SubtitleStore {
    private(set) var attached: [String: [FileReference]] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "attachedSubtitles"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([String: [FileReference]].self, from: data) {
            attached = saved
        }
    }

    func subtitles(for item: MediaItem) -> [FileReference] {
        attached[item.key] ?? []
    }

    /// Replaces the item's subtitles; an empty list removes them.
    func set(_ subtitles: [URL], for item: MediaItem) {
        attached[item.key] = subtitles.isEmpty ? nil : subtitles.map(FileReference.init(url:))
        save()
    }

    /// Adds subtitles to several videos at once, each keeping any it already has.
    func add(_ matches: [MediaItem: URL]) {
        for (item, subtitle) in matches {
            var list = attached[item.key] ?? []
            if !list.contains(where: { $0.path == subtitle.path }) { list.append(FileReference(url: subtitle)) }
            attached[item.key] = list
        }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(attached) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

/// Pairs videos with subtitle files by name, as the Figma's "Add Subtitles" dialog shows.
enum SubtitleMatcher {
    static let extensions: Set<String> = ["srt", "ass", "ssa", "vtt", "sub", "smi", "ttml"]

    static func isSubtitle(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    /// The best subtitle for each video, using each file once:
    /// 1. the same name ("Movie.srt" for "Movie.mp4"),
    /// 2. the name plus a language or tag ("Movie.en.srt", "Movie_English.srt"),
    /// 3. the same episode ("S01E02" in both names).
    static func match(videos: [URL], subtitles: [URL], preferredLanguage: String = "") -> [URL: URL] {
        var result: [URL: URL] = [:]
        var unused = subtitles.sorted { rank($0, language: preferredLanguage) < rank($1, language: preferredLanguage) }
        for pass in 0..<3 {
            for video in videos where result[video] == nil {
                let name = normalized(video)
                let found = unused.firstIndex { subtitle in
                    let candidate = normalized(subtitle)
                    switch pass {
                    case 0: return candidate == name
                    case 1:
                        guard candidate.hasPrefix(name), let next = candidate.dropFirst(name.count).first else { return false }
                        return " ._-([".contains(next)
                    default:
                        guard let episode = episode(in: name) else { return false }
                        return self.episode(in: candidate) == episode
                    }
                }
                if let found {
                    result[video] = unused.remove(at: found)
                }
            }
        }
        return result
    }

    /// A file's name without extension, lowercased.
    static func normalized(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent.lowercased()
    }

    /// "s01e02" from "Show.S1E2" or "show_s01e02", or nil.
    static func episode(in name: String) -> String? {
        guard let match = name.firstMatch(of: /s(\d{1,2})[ ._-]?e(\d{1,3})/) else { return nil }
        guard let season = Int(match.1), let episode = Int(match.2) else { return nil }
        return String(format: "s%02de%02d", season, episode)
    }

    /// Files naming the preferred language ("en", "eng" or "English" as a separate word)
    /// come first, so they win a tie.
    private static func rank(_ url: URL, language: String) -> Int {
        guard !language.isEmpty else { return 0 }
        let words = Set(normalized(url).split(whereSeparator: { " ._-()[]".contains($0) }).map(String.init))
        let code = language.lowercased()
        var names: Set<String> = [code]
        if let english = Locale(identifier: "en").localizedString(forLanguageCode: code)?.lowercased() { names.insert(english) }
        if let threeLetter = Locale.Language(identifier: code).languageCode?.identifier(.alpha3) { names.insert(threeLetter) }
        return words.isDisjoint(with: names) ? 1 : 0
    }
}
