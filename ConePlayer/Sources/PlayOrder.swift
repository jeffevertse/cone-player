import Foundation

/// Repeat, as in the Playback menu: off, the whole queue, or the current item.
enum RepeatMode: String, CaseIterable, Sendable {
    case off, all, one

    @MainActor var title: String {
        switch self {
        case .off: L("Off")
        case .all: L("All")
        case .one: L("One")
        }
    }

    /// The control bar's button: off → all → one → off.
    var following: RepeatMode {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}

/// The order the queue plays in. Without shuffle it's the queue itself; with shuffle the
/// item playing comes first and the rest follow in random order, so nothing repeats
/// until everything has played.
struct PlayOrder: Equatable {
    private(set) var items: [MediaItem] = []

    /// Starts over from `queue`, with `current` first when shuffled.
    mutating func reset(
        queue: [MediaItem], current: MediaItem?, shuffled: Bool,
        using generator: inout some RandomNumberGenerator
    ) {
        guard shuffled else {
            items = queue
            return
        }
        var rest = queue.filter { $0 != current }
        rest.shuffle(using: &generator)
        items = (current.map { queue.contains($0) ? [$0] : [] } ?? []) + rest
    }

    /// Adds items that joined the queue: at the end, or when shuffled at random places
    /// after `current`, so they still play before the queue starts again.
    mutating func add(_ newItems: [MediaItem], after current: MediaItem?, shuffled: Bool,
                      using generator: inout some RandomNumberGenerator) {
        let newItems = newItems.filter { !items.contains($0) }
        guard shuffled else {
            items += newItems
            return
        }
        let first = current.flatMap { items.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        for item in newItems {
            items.insert(item, at: Int.random(in: first...items.count, using: &generator))
        }
    }

    /// The item after `current`; past the end, the first one if `wraps`.
    func item(after current: MediaItem, wraps: Bool) -> MediaItem? {
        guard let index = items.firstIndex(of: current) else { return nil }
        if index + 1 < items.count { return items[index + 1] }
        return wraps ? items.first : nil
    }

    /// The item before `current`; before the start, the last one if `wraps`.
    func item(before current: MediaItem, wraps: Bool) -> MediaItem? {
        guard let index = items.firstIndex(of: current) else { return nil }
        if index > 0 { return items[index - 1] }
        return wraps ? items.last : nil
    }

    /// A new random order for the next time round, not starting with the item that just
    /// played (when there's another).
    mutating func reshuffle(avoidingFirst previous: MediaItem, using generator: inout some RandomNumberGenerator) {
        items.shuffle(using: &generator)
        if items.count > 1, items.first == previous {
            items.swapAt(0, Int.random(in: 1..<items.count, using: &generator))
        }
    }
}
