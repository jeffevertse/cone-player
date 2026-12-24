import Foundation
import Testing
@testable import ConePlayer

struct ControlBarLayoutTests {
    @Test func standardMatchesTheOriginalBar() {
        let layout = ControlBarLayout.standard
        #expect(layout.style == .oneRow)
        #expect(layout.center == [.previous, .jumpBack, .playPause, .jumpForward, .next])
        #expect(layout.trailing == [.volume, .record, .audioTrack, .subtitles, .queue])
    }

    @Test func paletteOffersWhatIsNotInTheBarPlusSpacersAndDividers() {
        var layout = ControlBarLayout.standard
        #expect(!layout.available.contains(.playPause))
        #expect(layout.available.contains(.stop))
        layout.add(.spacer, at: .init(zone: .leading, index: 0))
        layout.add(.spacer, at: .init(zone: .leading, index: 0))
        #expect(layout.leading == [.spacer, .spacer])
        #expect(layout.available.contains(.spacer))
    }

    @Test func addingAnItemAlreadyInTheBarMovesIt() {
        var layout = ControlBarLayout.standard
        layout.add(.queue, at: .init(zone: .leading, index: 0))
        #expect(layout.leading == [.queue])
        #expect(!layout.trailing.contains(.queue))
    }

    @Test func movingWithinAGroupLandsBeforeTheTarget() {
        var layout = ControlBarLayout.standard
        // Previous dropped on Next: it ends up just before Next.
        layout.move(from: .init(zone: .center, index: 0), to: .init(zone: .center, index: 4))
        #expect(layout.center == [.jumpBack, .playPause, .jumpForward, .previous, .next])
        // Next dropped on Jump Back: first.
        layout.move(from: .init(zone: .center, index: 4), to: .init(zone: .center, index: 0))
        #expect(layout.center == [.next, .jumpBack, .playPause, .jumpForward, .previous])
    }

    @Test func movingToAnotherGroupAndRemoving() {
        var layout = ControlBarLayout.standard
        layout.move(from: .init(zone: .trailing, index: 0), to: .init(zone: .leading, index: 0))
        #expect(layout.leading == [.volume])
        layout.remove(at: .init(zone: .leading, index: 0))
        #expect(layout.leading.isEmpty)
        #expect(layout.available.contains(.volume))
        // Out of range does nothing.
        layout.remove(at: .init(zone: .leading, index: 3))
        layout.move(from: .init(zone: .leading, index: 3), to: .init(zone: .center, index: 0))
        #expect(layout.center.count == 5)
    }

    @Test func unknownItemsFromALaterVersionAreSkipped() throws {
        let json = #"{"style":"Two Rows","leading":["title","hologram"],"center":["playPause"],"trailing":[]}"#
        let layout = try JSONDecoder().decode(ControlBarLayout.self, from: Data(json.utf8))
        #expect(layout.style == .twoRows)
        #expect(layout.leading == [.title])
        #expect(layout.center == [.playPause])
    }

    @Test @MainActor func layoutIsSaved() {
        let defaults = TemporaryDefaults()
        let settings = SettingsStore(defaults: defaults.defaults)
        settings.controlBarLayout.style = .twoRows
        settings.controlBarLayout.leading = [.title]
        let reloaded = SettingsStore(defaults: defaults.defaults).controlBarLayout
        #expect(reloaded.style == .twoRows)
        #expect(reloaded.leading == [.title])
    }
}

struct ControlBarNameTests {
    @Test @MainActor func longNamesKeepTheirStartAndEnd() {
        #expect(ControlBar.shortened("S01") == "S01")
        let short = ControlBar.shortened("A very long folder name that keeps going", to: 20)
        #expect(short == "A very lo…eps going")
        #expect(short.count == 19)
    }
}
