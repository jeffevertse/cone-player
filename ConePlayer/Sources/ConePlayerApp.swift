import SwiftUI
import VLCKit
import UniformTypeIdentifiers

@main
struct ConePlayerApp: App {
    @State private var settings: SettingsStore
    @State private var player: PlayerController
    @State private var history: PlaybackHistory
    @State private var playlists: PlaylistStore
    @State private var favorites: FavoritesStore
    @State private var networkBrowser = NetworkBrowser()
    @State private var dialogs = DialogCenter()
    @State private var updates = UpdateController()
    @State private var library: MediaLibrary
    @State private var thumbnails = ThumbnailStore()
    @State private var mediaInfo = MediaInfoStore()
    @State private var subtitles: SubtitleStore
    @State private var audioTracks: AudioTrackStore
    @State private var navigation: Navigation
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
        let defaults = UITesting.isAnyTest ? UITesting.freshDefaults() : .standard
        let settings = SettingsStore(defaults: defaults)
        _settings = State(initialValue: settings)
        _playlists = State(initialValue: PlaylistStore(defaults: defaults))
        _favorites = State(initialValue: FavoritesStore(defaults: defaults))
        _library = State(initialValue: MediaLibrary(defaults: defaults, includesStandardFolders: !UITesting.isAnyTest))
        let navigation = Navigation()
        navigation.section = settings.startScreen
        // UI tests start from empty preferences, so they ask for the welcome explicitly.
        let showsOnboarding = UITesting.isAnyTest ? ProcessInfo.processInfo.arguments.contains("-ShowOnboarding") : true
        navigation.isShowingOnboarding = showsOnboarding && !settings.hasSeenOnboarding
        _navigation = State(initialValue: navigation)
        let history = PlaybackHistory(defaults: defaults)
        _history = State(initialValue: history)
        let subtitles = SubtitleStore(defaults: defaults)
        _subtitles = State(initialValue: subtitles)
        let player = PlayerController(settings: settings, history: history)
        player.attachedSubtitles = { item in subtitles.subtitles(for: item).map { $0.resolve() } }
        let audioTracks = AudioTrackStore(defaults: defaults)
        _audioTracks = State(initialValue: audioTracks)
        player.attachedAudio = { item in audioTracks.tracks(for: item).map { $0.resolve() } }
        _player = State(initialValue: player)
    }

    var body: some Scene {
        // One window, not a WindowGroup: there is one player, and a WindowGroup opens a
        // new window for every file opened from Finder while the app is running.
        Window("Cone Player", id: "main") {
            RootView()
                .environment(player)
                .environment(library)
                .environment(thumbnails)
                .environment(mediaInfo)
                .environment(subtitles)
                .environment(audioTracks)
                .environment(navigation)
                .environment(history)
                .environment(playlists)
                .environment(favorites)
                .environment(settings)
                .environment(networkBrowser)
                .environment(dialogs)
                .task {
                    settings.applyAppearance()
                    dialogs.attach(to: [player.vlcLibrary, VLCLibrary.shared()])
                    player.onNewLibrary = { dialogs.attach(to: [$0]) }
                }
                .tint(Theme.accent)
                .frame(minWidth: 960, minHeight: 600)
                .fileImporter(
                    isPresented: $navigation.isImporting,
                    allowedContentTypes: [.movie, .audio],
                    allowsMultipleSelection: true
                ) { result in
                    if case .success(let urls) = result { open(urls) }
                }
                .modifier(FileOpenRouter(delegate: appDelegate, open: open))
                .sheet(isPresented: $navigation.isShowingOnboarding) {
                    OnboardingView()
                        .environment(settings)
                        .environment(library)
                }
                .sheet(isPresented: $navigation.isCreatingProfile) {
                    NewProfileSheet()
                        .environment(settings)
                }
                .sheet(isPresented: $navigation.isOpeningStream) {
                    NetworkStreamSheet()
                        .environment(player)
                        .environment(history)
                        .environment(navigation)
                }
                .appLanguage()
        }
        .defaultSize(width: 1440, height: 900)
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updates.checkForUpdates() }
                    .disabled(!updates.canCheckForUpdates)
            }
            CommandGroup(replacing: .newItem) {
                Button("Open File…") { navigation.isImporting = true }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .openFile))
                Button("Open Network Stream…") { navigation.isOpeningStream = true }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .openStream))
                Divider()
                ProfileMenu()
                    .environment(settings)
                    .environment(navigation)
            }
            CommandGroup(before: .sidebar) {
                Button("Show Library") { navigation.screen = .library }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .showLibrary))
                Button("Show Player") { navigation.screen = .player }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .showPlayer))
                    .disabled(player.current == nil)
                Button("Customize Control Bar…") {
                    navigation.screen = .player
                    navigation.isCustomizingControlBar = true
                }
                .disabled(player.current == nil)
                Divider()
            }
            CommandGroup(after: .textEditing) {
                Button("Find") {
                    navigation.screen = .library
                    navigation.isSearchFocused = true
                }
                .keyboardShortcut(shortcuts.menuShortcut(for: .find))
            }
            CommandGroup(after: .help) {
                Button("Welcome to Cone Player") { navigation.isShowingOnboarding = true }
            }
            CommandMenu("Playback") {
                // Shortcuts without ⌘ or ⌃ (Space by default) are handled by KeyShortcutMonitor,
                // so they still type in text fields.
                Button(player.isPlaying ? "Pause" : "Play") { player.togglePlayPause() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .playPause))
                Button("Next") { player.next() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .next))
                Button("Previous") { player.previous() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .previous))
                Button("Jump Forward \(settings.jumpInterval)s") { player.jumpForward() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .jumpForward))
                Button("Jump Back \(settings.jumpInterval)s") { player.jumpBack() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .jumpBack))
                Divider()
                // ⌘L (Repeat in Settings › Shortcuts) steps through these from the key handler.
                Picker("Repeat", selection: Binding(get: { player.repeatMode }, set: { player.setRepeatMode($0) })) {
                    ForEach(RepeatMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Toggle("Shuffle", isOn: Binding(get: { player.isShuffled }, set: { player.setShuffled($0) }))
                    .keyboardShortcut(shortcuts.menuShortcut(for: .shuffle))
                Divider()
                Button("Volume Up") { player.volumeUp() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .volumeUp))
                Button("Volume Down") { player.volumeDown() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .volumeDown))
                Button(player.isMuted ? "Unmute" : "Mute") { player.toggleMute() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .mute))
                Divider()
                Button(player.isRecording ? "Stop Recording" : "Start Recording") { player.toggleRecording() }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .record))
                    .disabled(player.current == nil)
                Divider()
                Button("Stop") { player.stop(); navigation.screen = .library }
                    .keyboardShortcut(shortcuts.menuShortcut(for: .stop))
            }
        }

        Settings {
            SettingsView()
                .environment(settings)
                .environment(updates)
                .environment(library)
                .environment(history)
                .environment(playlists)
                .appLanguage()
        }
    }

    private var shortcuts: ShortcutMap { settings.shortcuts }

    /// Plays the first file and queues the rest.
    private func open(_ urls: [URL]) {
        let items = urls.compactMap { MediaItem(url: $0) }
        guard let first = items.first else { return }
        player.play(first, in: items)
        navigation.screen = .player
    }
}

/// Receives files opened from Finder or the Dock. SwiftUI's `onOpenURL` gives a `Window`
/// scene only the first file of a multi-file open, so the delegate takes them all at once.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set once the main window exists; files opened before that wait in `pending`.
    var handler: (([URL]) -> Void)? {
        didSet {
            guard let handler, !pending.isEmpty else { return }
            handler(pending)
            pending = []
        }
    }
    private var pending: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        if let handler { handler(urls) } else { pending += urls }
    }

    /// A single-window SwiftUI app quits when its window closes; keep running, as before,
    /// so playback and the menu bar stay available.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

/// Connects the delegate to the player, and reopens the main window if it was closed.
private struct FileOpenRouter: ViewModifier {
    let delegate: AppDelegate
    let open: ([URL]) -> Void
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            delegate.handler = { urls in
                openWindow(id: "main")
                open(urls)
            }
        }
    }
}

/// UI tests launch the app with `-UITesting`: it then starts from empty preferences of
/// its own and skips Movies/Music, so tests are repeatable and never touch real data.
enum UITesting {
    static let isEnabled = ProcessInfo.processInfo.arguments.contains("-UITesting")
    /// The app is the host for the unit tests, which run inside it.
    static let isHostingUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    /// Either kind of test: start from empty preferences and don't scan Movies/Music. Reading
    /// Music makes macOS ask for media library access, and tests would wait for an answer.
    static var isAnyTest: Bool { isEnabled || isHostingUnitTests }

    static let suite = "com.jeffevertse.ConePlayer.UITesting"

    static func freshDefaults() -> UserDefaults {
        // A test that relaunches passes -UITestingKeep to see what the first launch saved.
        if !ProcessInfo.processInfo.arguments.contains("-UITestingKeep") {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        return UserDefaults(suiteName: suite) ?? .standard
    }
}
