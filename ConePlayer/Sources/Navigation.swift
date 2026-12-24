import Observation

enum LibrarySection: String, CaseIterable, Identifiable {
    case home = "Home"
    case videos = "Videos"
    case music = "Music"
    case network = "Network"
    case playlists = "Playlists"
    case recent = "Recent"

    var id: Self { self }

    /// Shown in the sidebar and headers, in the chosen language.
    @MainActor var title: String {
        switch self {
        case .home: L("Home")
        case .videos: L("Videos")
        case .music: L("Music")
        case .network: L("Network")
        case .playlists: L("Playlists")
        case .recent: L("Recent")
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .videos: "play.rectangle"
        case .music: "music.note"
        case .network: "dot.radiowaves.left.and.right"
        case .playlists: "list.triangle"
        case .recent: "clock.arrow.circlepath"
        }
    }

    /// Videos and Music are browsed by folder; Playlists and Recent aren't.
    var hasFolders: Bool { self == .videos || self == .music }
}

/// Which screen the window shows: the library (with the miniplayer) or the full player.
@MainActor
@Observable
final class Navigation {
    enum Screen { case library, player }

    var screen: Screen = .library
    /// Switching section returns to its top level and clears folder history.
    var section: LibrarySection = .home {
        didSet {
            folderPath = []
            backStack = []
            forwardStack = []
        }
    }
    /// The folder shown in the library, relative to the section's top level.
    private(set) var folderPath: [String] = []
    private var backStack: [[String]] = []
    private var forwardStack: [[String]] = []

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    func showFolder(_ path: [String]) {
        guard path != folderPath else { return }
        backStack.append(folderPath)
        forwardStack = []
        folderPath = path
    }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(folderPath)
        folderPath = previous
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(folderPath)
        folderPath = next
    }
    var isImporting = false
    var isSearchFocused = false
    var isOpeningStream = false
    /// File › Profile › New Profile…
    var isCreatingProfile = false
    var isShowingOnboarding = false
    var isCustomizingControlBar = false
    /// Add Subtitles, chosen from a menu.
    var subtitleRequest: SubtitleRequest?
    /// Export Playlist…: shows the save panel for this playlist.
    var playlistToExport: Playlist?
}
