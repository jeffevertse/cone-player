import AppKit
import Foundation
import SwiftUI
import Testing
@testable import ConePlayer

/// Editable keyboard shortcuts.
@MainActor
struct ShortcutTests {
    private func keyEvent(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = []) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                         context: nil, characters: characters, charactersIgnoringModifiers: characters,
                         isARepeat: false, keyCode: code)
    }

    @Test func showsLikeMacMenus() {
        #expect(Shortcut("right", command: true, option: true).displayString == "⌥⌘→")
        #expect(Shortcut("f").displayString == "F")
        #expect(Shortcut("space").displayString == "Space")
        #expect(Shortcut("k", command: true, control: true, shift: true).displayString == "⌃⇧⌘K")
    }

    @Test func readsKeyPresses() throws {
        let n = try #require(keyEvent("n", code: 45))
        #expect(Shortcut(event: n) == Shortcut("n"))
        let arrow = try #require(keyEvent("\u{F703}", code: 124, flags: [.command, .option]))
        #expect(Shortcut(event: arrow) == Shortcut("right", command: true, option: true))
        let escape = try #require(keyEvent("\u{1B}", code: 53))
        #expect(Shortcut(event: escape) == nil)
    }

    @Test func onlyCommandOrControlShortcutsGoInMenus() {
        #expect(Shortcut("r", command: true).isMenuShortcut)
        #expect(Shortcut("r", control: true).isMenuShortcut)
        #expect(!Shortcut("r").isMenuShortcut)
        #expect(!Shortcut("r", option: true).isMenuShortcut)
    }

    @Test func defaultsHaveNoClashes() {
        let shortcuts = ShortcutAction.allCases.compactMap(\.defaultShortcut)
        #expect(Set(shortcuts).count == shortcuts.count)
    }

    @Test func aKeyMovesToItsNewAction() {
        var map = ShortcutMap()
        let displaced = map.set(Shortcut("space"), for: .toggleFullScreen)
        #expect(displaced == .playPause)
        #expect(map.shortcut(for: .toggleFullScreen) == Shortcut("space"))
        #expect(map.shortcut(for: .playPause) == nil)
    }

    @Test func resettingAndSettingTheDefaultLeaveNoChange() {
        var map = ShortcutMap()
        map.set(Shortcut("n"), for: .next)
        #expect(!map.isDefault)
        map.reset(.next)
        #expect(map.isDefault)
        map.set(Shortcut("right", command: true, option: true), for: .next)
        #expect(map.isDefault)
    }

    @Test func plainKeysGoToTheKeyHandlerAndMenuKeysToMenus() {
        var map = ShortcutMap()
        map.set(Shortcut("n"), for: .next)
        #expect(map.keyMonitorAction(for: Shortcut("n")) == .next)
        #expect(map.menuShortcut(for: .next) == nil)
        #expect(map.keyMonitorAction(for: Shortcut("r", command: true)) == nil)
        #expect(map.menuShortcut(for: .record) == KeyboardShortcut("r", modifiers: .command))
        // Full screen has no menu item of ours, so even ⌘ shortcuts go to the key handler.
        map.set(Shortcut("f", command: true, shift: true), for: .toggleFullScreen)
        #expect(map.keyMonitorAction(for: Shortcut("f", command: true, shift: true)) == .toggleFullScreen)
    }

    @Test @MainActor func changesAreSavedIncludingRemovals() {
        let defaults = TemporaryDefaults()
        let settings = SettingsStore(defaults: defaults.defaults)
        var map = settings.shortcuts
        map.set(Shortcut("n"), for: .next)
        map.set(nil, for: .record)
        settings.shortcuts = map
        let reloaded = SettingsStore(defaults: defaults.defaults)
        #expect(reloaded.shortcuts.shortcut(for: .next) == Shortcut("n"))
        #expect(reloaded.shortcuts.shortcut(for: .record) == nil)
        #expect(reloaded.shortcuts.shortcut(for: .stop) == Shortcut(".", command: true))
    }
}
