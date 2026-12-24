import Foundation

/// One thing the control bar can show, from the Figma's "Customize Player" palette.
/// Left out because the player can't do them yet: Snapshot, Picture in Picture, HDR, Zoom,
/// Right Sidebar, Thumbnail, Artist and Playlist Name, Chapters and Bookmarks.
enum ControlItem: String, Codable, CaseIterable, Identifiable, Sendable {
    case spacer, divider
    case previous, jumpBack, playPause, jumpForward, next, stop, replay, repeatMode, shuffle
    case volume, playbackSpeed, audioTrack, subtitles, record, queue, fullScreen
    case title, folderName, favorite, properties, goHome, playlists, settings, quit

    var id: String { rawValue }

    /// Spacers and dividers can be used any number of times; everything else once.
    var isRepeatable: Bool { self == .spacer || self == .divider }

    /// The name in the palette; for buttons also their spoken label.
    var name: String {
        switch self {
        case .spacer: "Spacer"
        case .divider: "Divider"
        case .previous: "Previous"
        case .jumpBack: "Jump Back"
        case .playPause: "Play/Pause"
        case .jumpForward: "Jump Forward"
        case .next: "Next"
        case .stop: "Stop"
        case .replay: "Replay"
        case .repeatMode: "Repeat"
        case .shuffle: "Shuffle"
        case .volume: "Volume"
        case .playbackSpeed: "Playback Speed"
        case .audioTrack: "Audio Track"
        case .subtitles: "Subtitles"
        case .record: "Record"
        case .queue: "Queue"
        case .fullScreen: "Full Screen"
        case .title: "Title"
        case .folderName: "Folder Name"
        case .favorite: "Favorite"
        case .properties: "Properties"
        case .goHome: "Go Home"
        case .playlists: "Playlists"
        case .settings: "Settings"
        case .quit: "Quit"
        }
    }

    var symbol: String {
        switch self {
        case .spacer: "square.dashed"
        case .divider: "line.diagonal"
        case .previous: "backward.end.fill"
        case .jumpBack: "gobackward"
        case .playPause: "playpause.fill"
        case .jumpForward: "goforward"
        case .next: "forward.end.fill"
        case .stop: "stop.fill"
        case .replay: "arrow.counterclockwise"
        case .repeatMode: "repeat"
        case .shuffle: "shuffle"
        case .volume: "speaker.wave.2"
        case .playbackSpeed: "gauge.with.dots.needle.67percent"
        case .audioTrack: "waveform"
        case .subtitles: "captions.bubble"
        case .record: "record.circle"
        case .queue: "list.bullet"
        case .fullScreen: "arrow.up.left.and.arrow.down.right"
        case .title: "textformat"
        case .folderName: "folder"
        case .favorite: "heart"
        case .properties: "info.circle"
        case .goHome: "house"
        case .playlists: "list.triangle"
        case .settings: "gearshape"
        case .quit: "rectangle.portrait.and.arrow.right"
        }
    }
}

/// What the control bar shows and where: the Figma's one-row bar (seek bar between the
/// centre and right groups) or two rows (seek bar on top, three groups below).
struct ControlBarLayout: Codable, Equatable, Sendable {
    enum Style: String, Codable, CaseIterable, Sendable {
        case oneRow = "One Row"
        case twoRows = "Two Rows"
    }

    enum Zone: String, Codable, CaseIterable, Sendable {
        case leading, center, trailing

        var name: String {
            switch self {
            case .leading: "Left"
            case .center: "Centre"
            case .trailing: "Right"
            }
        }
    }

    /// A place in the bar.
    struct Slot: Hashable, Sendable {
        var zone: Zone
        var index: Int
    }

    var style: Style = .oneRow
    var leading: [ControlItem] = []
    var center: [ControlItem] = [.previous, .jumpBack, .playPause, .jumpForward, .next]
    var trailing: [ControlItem] = [.volume, .record, .audioTrack, .subtitles, .queue]

    /// The bar as it was before it could be changed.
    static let standard = ControlBarLayout()

    subscript(zone: Zone) -> [ControlItem] {
        get {
            switch zone {
            case .leading: leading
            case .center: center
            case .trailing: trailing
            }
        }
        set {
            switch zone {
            case .leading: leading = newValue
            case .center: center = newValue
            case .trailing: trailing = newValue
            }
        }
    }

    var items: [ControlItem] { leading + center + trailing }

    /// The palette: what isn't in the bar yet, plus spacers and dividers.
    var available: [ControlItem] {
        let used = Set(items)
        return ControlItem.allCases.filter { $0.isRepeatable || !used.contains($0) }
    }

    func slot(of item: ControlItem) -> Slot? {
        for zone in Zone.allCases {
            if let index = self[zone].firstIndex(of: item) { return Slot(zone: zone, index: index) }
        }
        return nil
    }

    /// Adds an item from the palette at `slot`, or at the end of the zone. An item already
    /// in the bar (other than a spacer or divider) moves instead of appearing twice.
    mutating func add(_ item: ControlItem, at slot: Slot) {
        if !item.isRepeatable, let existing = self.slot(of: item) {
            move(from: existing, to: slot)
            return
        }
        var zoneItems = self[slot.zone]
        zoneItems.insert(item, at: min(max(slot.index, 0), zoneItems.count))
        self[slot.zone] = zoneItems
    }

    /// Moves the item at `source` so it lands before what was at `destination`.
    mutating func move(from source: Slot, to destination: Slot) {
        guard self[source.zone].indices.contains(source.index) else { return }
        var target = destination
        if source.zone == destination.zone, source.index < destination.index { target.index -= 1 }
        let item = self[source.zone].remove(at: source.index)
        var zoneItems = self[target.zone]
        zoneItems.insert(item, at: min(max(target.index, 0), zoneItems.count))
        self[target.zone] = zoneItems
    }

    mutating func remove(at slot: Slot) {
        guard self[slot.zone].indices.contains(slot.index) else { return }
        self[slot.zone].remove(at: slot.index)
    }

    // Items saved by a later version that this one doesn't know are skipped.
    private enum CodingKeys: String, CodingKey { case style, leading, center, trailing }

    init() {}

    init(style: Style, leading: [ControlItem], center: [ControlItem], trailing: [ControlItem]) {
        self.style = style
        self.leading = leading
        self.center = center
        self.trailing = trailing
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        style = (try? container.decode(Style.self, forKey: .style)) ?? .oneRow
        func items(_ key: CodingKeys) -> [ControlItem] {
            ((try? container.decode([String].self, forKey: key)) ?? []).compactMap(ControlItem.init(rawValue:))
        }
        leading = items(.leading)
        center = items(.center)
        trailing = items(.trailing)
    }
}
