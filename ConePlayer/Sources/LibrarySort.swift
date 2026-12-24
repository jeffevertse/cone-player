import Foundation

/// The library's sort orders, as in the Figma's "Sorting Options" menu.
enum LibrarySort: String, CaseIterable, Identifiable {
    /// Recent's and a playlist's own order.
    case original
    case unwatchedFirst, watchedFirst
    case newestFirst, oldestFirst
    case titleAscending, titleDescending
    case artistAscending, artistDescending
    case albumAscending, albumDescending
    case trackAscending, trackDescending
    case discAscending, discDescending
    case locationAscending, locationDescending

    var id: Self { self }

    @MainActor var title: String {
        switch self {
        case .original: L("Original Order")
        case .unwatchedFirst: L("Unwatched First")
        case .watchedFirst: L("Watched First")
        case .newestFirst: L("Newest First")
        case .oldestFirst: L("Oldest First")
        case .titleAscending: L("Title A–Z")
        case .titleDescending: L("Title Z–A")
        case .artistAscending: L("Artist A–Z")
        case .artistDescending: L("Artist Z–A")
        case .albumAscending: L("Album A–Z")
        case .albumDescending: L("Album Z–A")
        case .trackAscending: L("Track Number Ascending")
        case .trackDescending: L("Track Number Descending")
        case .discAscending: L("Disc Number Ascending")
        case .discDescending: L("Disc Number Descending")
        case .locationAscending: L("Location Ascending")
        case .locationDescending: L("Location Descending")
        }
    }

    /// The menu's groups, separated by dividers. Music tags only where there's music.
    static func groups(includesOriginal: Bool, includesMusicTags: Bool) -> [[LibrarySort]] {
        var groups: [[LibrarySort]] = []
        if includesOriginal { groups.append([.original]) }
        groups += [[.unwatchedFirst, .watchedFirst], [.newestFirst, .oldestFirst], [.titleAscending, .titleDescending]]
        if includesMusicTags {
            groups += [
                [.artistAscending, .artistDescending], [.albumAscending, .albumDescending],
                [.trackAscending, .trackDescending], [.discAscending, .discDescending],
            ]
        }
        groups.append([.locationAscending, .locationDescending])
        return groups
    }

    /// Needs tags from `MediaInfoStore`.
    var needsInfo: Bool {
        switch self {
        case .artistAscending, .artistDescending, .albumAscending, .albumDescending,
             .trackAscending, .trackDescending, .discAscending, .discDescending: true
        default: false
        }
    }

    /// Sorts stably: items that compare equal keep their order, sorted by title. Items
    /// without the tag being sorted on go last in both directions.
    func sorted(_ items: [MediaItem], isWatched: (MediaItem) -> Bool, info: (MediaItem) -> MediaInfo?) -> [MediaItem] {
        guard self != .original else { return items }
        let byTitle = items.enumerated().sorted { a, b in
            switch Self.compareText(a.element.title, b.element.title) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: a.offset < b.offset
            }
        }.map(\.element)

        switch self {
        case .original, .titleAscending: return byTitle
        case .titleDescending: return byTitle.reversed()
        case .unwatchedFirst: return byTitle.filter { !isWatched($0) } + byTitle.filter(isWatched)
        case .watchedFirst: return byTitle.filter(isWatched) + byTitle.filter { !isWatched($0) }
        case .newestFirst: return stable(byTitle) { $0.dateAdded > $1.dateAdded }
        case .oldestFirst: return stable(byTitle) { $0.dateAdded < $1.dateAdded }
        case .locationAscending: return stable(byTitle) { Self.compareText($0.key, $1.key) == .orderedAscending }
        case .locationDescending: return stable(byTitle) { Self.compareText($0.key, $1.key) == .orderedDescending }
        case .artistAscending, .artistDescending:
            return byTag(byTitle, ascending: self == .artistAscending) { info($0)?.artist }
        case .albumAscending, .albumDescending:
            return byTag(byTitle, ascending: self == .albumAscending) { info($0)?.album }
        case .trackAscending, .trackDescending:
            return byNumber(byTitle, ascending: self == .trackAscending) { info($0)?.trackNumber }
        case .discAscending, .discDescending:
            // Within a disc, by track.
            let byTrack = byNumber(byTitle, ascending: true) { info($0)?.trackNumber }
            return byNumber(byTrack, ascending: self == .discAscending) { info($0)?.discNumber }
        }
    }

    private static func compareText(_ a: String, _ b: String) -> ComparisonResult {
        a.localizedStandardCompare(b)
    }

    private func stable(_ items: [MediaItem], _ areInOrder: (MediaItem, MediaItem) -> Bool) -> [MediaItem] {
        items.enumerated().sorted { a, b in
            if areInOrder(a.element, b.element) { return true }
            if areInOrder(b.element, a.element) { return false }
            return a.offset < b.offset
        }.map(\.element)
    }

    private func byTag(_ items: [MediaItem], ascending: Bool, _ tag: (MediaItem) -> String?) -> [MediaItem] {
        let tagged = items.filter { tag($0) != nil }
        let sorted = stable(tagged) { a, b in
            let order = Self.compareText(tag(a) ?? "", tag(b) ?? "")
            return ascending ? order == .orderedAscending : order == .orderedDescending
        }
        return sorted + items.filter { tag($0) == nil }
    }

    private func byNumber(_ items: [MediaItem], ascending: Bool, _ number: (MediaItem) -> Int?) -> [MediaItem] {
        let numbered = items.filter { number($0) != nil }
        let sorted = stable(numbered) { a, b in
            ascending ? (number(a) ?? 0) < (number(b) ?? 0) : (number(a) ?? 0) > (number(b) ?? 0)
        }
        return sorted + items.filter { number($0) == nil }
    }
}
