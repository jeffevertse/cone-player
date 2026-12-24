import Foundation
import Testing
@testable import ConePlayer

/// Repeat and shuffle: the order the queue plays in.
struct PlayOrderTests {
    /// The same "random" order every run.
    struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    private func items(_ count: Int) throws -> [MediaItem] {
        let folder = UUID().uuidString
        return try (1...count).map { try #require(MediaItem(url: testFileURL("\($0).mp4", folder: folder))) }
    }

    @Test func withoutShuffleItIsTheQueue() throws {
        let queue = try items(4)
        var order = PlayOrder()
        var generator = SeededGenerator(state: 1)
        order.reset(queue: queue, current: queue[2], shuffled: false, using: &generator)
        #expect(order.items == queue)
        #expect(order.item(after: queue[2], wraps: false) == queue[3])
        #expect(order.item(after: queue[3], wraps: false) == nil)
        #expect(order.item(before: queue[0], wraps: false) == nil)
    }

    @Test func shuffleKeepsTheCurrentItemFirstAndPlaysEveryItemOnce() throws {
        let queue = try items(20)
        var order = PlayOrder()
        var generator = SeededGenerator(state: 7)
        order.reset(queue: queue, current: queue[5], shuffled: true, using: &generator)
        #expect(order.items.first == queue[5])
        #expect(order.items.count == queue.count)
        #expect(Set(order.items) == Set(queue))
        #expect(order.items != queue)
    }

    @Test func repeatAllWrapsBothWays() throws {
        let queue = try items(3)
        var order = PlayOrder()
        var generator = SeededGenerator(state: 1)
        order.reset(queue: queue, current: nil, shuffled: false, using: &generator)
        #expect(order.item(after: queue[2], wraps: true) == queue[0])
        #expect(order.item(before: queue[0], wraps: true) == queue[2])
    }

    @Test func aSingleItemRepeatsItself() throws {
        let queue = try items(1)
        var order = PlayOrder()
        var generator = SeededGenerator(state: 1)
        order.reset(queue: queue, current: queue[0], shuffled: true, using: &generator)
        #expect(order.item(after: queue[0], wraps: true) == queue[0])
        #expect(order.item(after: queue[0], wraps: false) == nil)
    }

    @Test func addedItemsComeAfterTheCurrentOneWhenShuffled() throws {
        let queue = try items(10)
        let added = try items(5)
        var order = PlayOrder()
        var generator = SeededGenerator(state: 3)
        order.reset(queue: queue, current: queue[0], shuffled: true, using: &generator)
        // Move on a few items, then add.
        let current = order.items[4]
        order.add(added + [queue[1]], after: current, shuffled: true, using: &generator)
        let currentIndex = try #require(order.items.firstIndex(of: current))
        #expect(order.items.count == 15)
        for item in added {
            #expect(try #require(order.items.firstIndex(of: item)) > currentIndex)
        }
    }

    @Test func addedItemsGoAtTheEndWithoutShuffle() throws {
        let queue = try items(3)
        let added = try items(2)
        var order = PlayOrder()
        var generator = SeededGenerator(state: 1)
        order.reset(queue: queue, current: queue[0], shuffled: false, using: &generator)
        order.add(added, after: queue[0], shuffled: false, using: &generator)
        #expect(order.items == queue + added)
    }

    @Test func aNewRoundDoesNotStartWithTheItemThatJustPlayed() throws {
        let queue = try items(3)
        for seed in 0..<50 as Range<UInt64> {
            var order = PlayOrder()
            var generator = SeededGenerator(state: seed)
            order.reset(queue: queue, current: queue[0], shuffled: true, using: &generator)
            let last = try #require(order.items.last)
            order.reshuffle(avoidingFirst: last, using: &generator)
            #expect(order.items.first != last)
            #expect(Set(order.items) == Set(queue))
        }
    }

    @Test func repeatCyclesOffAllOne() {
        #expect(RepeatMode.off.following == .all)
        #expect(RepeatMode.all.following == .one)
        #expect(RepeatMode.one.following == .off)
    }

    @MainActor @Test func repeatAndShuffleAreRemembered() {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        #expect(settings.repeatMode == .off)
        #expect(!settings.isShuffled)
        settings.repeatMode = .one
        settings.isShuffled = true
        let reloaded = SettingsStore(defaults: temporary.defaults)
        #expect(reloaded.repeatMode == .one)
        #expect(reloaded.isShuffled)
    }
}
