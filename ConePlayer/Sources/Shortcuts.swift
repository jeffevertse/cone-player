import AppKit
import SwiftUI

/// A key plus modifiers, as set in Settings › Controls › Edit Keyboard Shortcuts.
struct Shortcut: Codable, Hashable, Sendable {
    /// A lowercase character, or one of `Shortcut.specialKeys`' names.
    var key: String
    var command = false
    var option = false
    var control = false
    var shift = false

    /// Keys without a character of their own: name → (key code, symbol, SwiftUI key).
    static let specialKeys: [String: (code: UInt16, symbol: String, key: KeyEquivalent)] = [
        "space": (49, "Space", .space),
        "return": (36, "↩", .return),
        "left": (123, "←", .leftArrow),
        "right": (124, "→", .rightArrow),
        "down": (125, "↓", .downArrow),
        "up": (126, "↑", .upArrow),
        "pageUp": (116, "⇞", .pageUp),
        "pageDown": (121, "⇟", .pageDown),
        "home": (115, "↖", .home),
        "end": (119, "↘", .end),
    ]

    /// A menu shortcut needs ⌘ or ⌃. Others (Space, F) are handled only when no text is
    /// being typed, so they don't swallow typing in the search field.
    var isMenuShortcut: Bool { command || control }

    /// As shown in Settings, with Space in the chosen language.
    @MainActor var displayString: String {
        var text = ""
        if control { text += "⌃" }
        if option { text += "⌥" }
        if shift { text += "⇧" }
        if command { text += "⌘" }
        if key == "space" { return text + L("Space") }
        return text + (Self.specialKeys[key]?.symbol ?? key.uppercased())
    }

    var keyboardShortcut: KeyboardShortcut? {
        let equivalent: KeyEquivalent
        if let special = Self.specialKeys[key] {
            equivalent = special.key
        } else if let character = key.first, key.count == 1 {
            equivalent = KeyEquivalent(character)
        } else {
            return nil
        }
        var modifiers: EventModifiers = []
        if command { modifiers.insert(.command) }
        if option { modifiers.insert(.option) }
        if control { modifiers.insert(.control) }
        if shift { modifiers.insert(.shift) }
        return KeyboardShortcut(equivalent, modifiers: modifiers)
    }

    /// The shortcut a key press makes, or nil for keys that can't be one (Escape, Tab,
    /// a modifier alone).
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        if let name = Self.specialKeys.first(where: { $0.value.code == event.keyCode })?.key {
            key = name
        } else if [53, 48].contains(event.keyCode) {
            return nil
        } else if let characters = event.charactersIgnoringModifiers?.lowercased(),
                  characters.count == 1, let scalar = characters.unicodeScalars.first,
                  CharacterSet.alphanumerics.union(.punctuationCharacters).union(.symbols).contains(scalar) {
            key = characters
        } else {
            return nil
        }
        command = flags.contains(.command)
        option = flags.contains(.option)
        control = flags.contains(.control)
        shift = flags.contains(.shift)
    }

    init(_ key: String, command: Bool = false, option: Bool = false, control: Bool = false, shift: Bool = false) {
        self.key = key
        self.command = command
        self.option = option
        self.control = control
        self.shift = shift
    }
}

/// Everything that has a keyboard shortcut, with its default.
enum ShortcutAction: String, CaseIterable, Identifiable, Codable, Sendable {
    case playPause, stop, next, previous, jumpForward, jumpBack, repeatMode, shuffle
    case volumeUp, volumeDown, mute, record
    case toggleFullScreen, showLibrary, showPlayer, find
    case openFile, openStream

    var id: Self { self }

    enum Group: String, CaseIterable {
        case playback = "Playback"
        case basic = "Window"
        case files = "Files"

        @MainActor var title: String {
            switch self {
            case .playback: L("Playback")
            case .basic: L("Window")
            case .files: L("Files")
            }
        }
    }

    var group: Group {
        switch self {
        case .playPause, .stop, .next, .previous, .jumpForward, .jumpBack, .repeatMode, .shuffle, .volumeUp, .volumeDown, .mute, .record: .playback
        case .toggleFullScreen, .showLibrary, .showPlayer, .find: .basic
        case .openFile, .openStream: .files
        }
    }

    @MainActor var title: String {
        switch self {
        case .playPause: L("Play / Pause")
        case .stop: L("Stop")
        case .next: L("Next")
        case .previous: L("Previous")
        case .jumpForward: L("Jump Forward")
        case .jumpBack: L("Jump Back")
        case .repeatMode: L("Repeat (Off, All, One)")
        case .shuffle: L("Shuffle")
        case .volumeUp: L("Volume Up")
        case .volumeDown: L("Volume Down")
        case .mute: L("Mute")
        case .record: L("Start / Stop Recording")
        case .toggleFullScreen: L("Toggle Full Screen")
        case .showLibrary: L("Show Library")
        case .showPlayer: L("Show Player")
        case .find: L("Search")
        case .openFile: L("Open File…")
        case .openStream: L("Open Network Stream…")
        }
    }

    /// Full screen is the system's View menu item, and Repeat's menu item picks one mode
    /// rather than stepping through them; their shortcuts work from the key handler.
    var hasMenuItem: Bool { self != .toggleFullScreen && self != .repeatMode }

    var defaultShortcut: Shortcut? {
        switch self {
        case .playPause: Shortcut("space")
        case .stop: Shortcut(".", command: true)
        case .next: Shortcut("right", command: true, option: true)
        case .previous: Shortcut("left", command: true, option: true)
        case .jumpForward: Shortcut("right", command: true)
        case .jumpBack: Shortcut("left", command: true)
        case .repeatMode: Shortcut("l", command: true)
        case .shuffle: Shortcut("s", command: true, option: true)
        case .volumeUp: Shortcut("up", command: true)
        case .volumeDown: Shortcut("down", command: true)
        case .mute: Shortcut("down", command: true, option: true)
        case .record: Shortcut("r", command: true)
        case .toggleFullScreen: Shortcut("f")
        case .showLibrary: Shortcut("1", command: true)
        case .showPlayer: Shortcut("2", command: true)
        case .find: Shortcut("f", command: true)
        case .openFile: Shortcut("o", command: true)
        case .openStream: Shortcut("n", command: true)
        }
    }
}

/// The shortcuts in use: the defaults, with the user's changes on top.
struct ShortcutMap: Codable, Equatable, Sendable {
    /// Only changed actions; a nil value means the user removed the shortcut.
    private(set) var changes: [ShortcutAction: Shortcut?] = [:]

    func shortcut(for action: ShortcutAction) -> Shortcut? {
        if let changed = changes[action] { return changed }
        return action.defaultShortcut
    }

    /// Sets an action's shortcut. Another action with the same one loses it, so a key
    /// never does two things; that action is returned.
    @discardableResult
    mutating func set(_ shortcut: Shortcut?, for action: ShortcutAction) -> ShortcutAction? {
        var displaced: ShortcutAction?
        if let shortcut {
            for other in ShortcutAction.allCases where other != action && self.shortcut(for: other) == shortcut {
                store(nil, for: other)
                displaced = other
            }
        }
        store(shortcut, for: action)
        return displaced
    }

    mutating func reset(_ action: ShortcutAction) {
        changes[action] = nil
    }

    private mutating func store(_ shortcut: Shortcut?, for action: ShortcutAction) {
        if shortcut == action.defaultShortcut {
            changes.removeValue(forKey: action)
        } else {
            changes[action] = .some(shortcut)
        }
    }

    /// The action a key press triggers outside the menus: shortcuts without ⌘ or ⌃, and
    /// actions that have no menu item of their own.
    func keyMonitorAction(for shortcut: Shortcut) -> ShortcutAction? {
        ShortcutAction.allCases.first { action in
            self.shortcut(for: action) == shortcut && (!shortcut.isMenuShortcut || !action.hasMenuItem)
        }
    }

    /// For a menu item: the shortcut when it can be a menu shortcut.
    func menuShortcut(for action: ShortcutAction) -> KeyboardShortcut? {
        guard let shortcut = shortcut(for: action), shortcut.isMenuShortcut else { return nil }
        return shortcut.keyboardShortcut
    }

    var isDefault: Bool { changes.isEmpty }

    // Saved as a list: JSON can't key a dictionary by an enum or hold a nil value directly.
    private struct Change: Codable { var action: ShortcutAction; var shortcut: Shortcut? }

    init() {}

    init(from decoder: Decoder) throws {
        let list = try [Change](from: decoder)
        for change in list { changes[change.action] = .some(change.shortcut) }
    }

    func encode(to encoder: Encoder) throws {
        try changes.map { Change(action: $0.key, shortcut: $0.value) }.encode(to: encoder)
    }
}
