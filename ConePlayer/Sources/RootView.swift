import SwiftUI

struct RootView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MediaLibrary.self) private var library
    @Environment(Navigation.self) private var navigation
    @Environment(DialogCenter.self) private var dialogs
    @State private var controls = ControlsVisibility()

    var body: some View {
        VStack(spacing: 0) {
            if navigation.screen == .player {
                TopBar()
                    .opacity(controls.isHidden ? 0 : 1)
                    .allowsHitTesting(!controls.isHidden)
                    .accessibilityHidden(controls.isHidden)
                    .onHover { controls.pointer(isOver: "top", $0) }
            }
            ZStack(alignment: .bottomTrailing) {
                switch navigation.screen {
                case .library:
                    // Laid out like Settings: one header strip across the window, with the
                    // library's toolbar in it, and the sidebar below.
                    HStack(spacing: 0) {
                        Sidebar()
                            .padding(.top, Theme.headerHeight)
                        LibraryScreen()
                    }
                    .background(alignment: .top) {
                        Theme.settingsHeader
                            .frame(height: Theme.headerHeight)
                            .overlay(alignment: .bottom) { Theme.barStroke.frame(height: 1) }
                    }
                    .overlay(alignment: .topLeading) { HeaderMark() }
                    if player.current != nil && player.settings.showsMiniplayer {
                        Miniplayer()
                            .padding(6)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                case .player:
                    PlayerScreen()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.canvas)
        .animation(.easeInOut(duration: 0.3), value: controls.isHidden)
        .environment(controls)
        .onAppear {
            controls.startWatchingPointer()
            controls.canHide = { [player, navigation] in
                guard navigation.screen == .player, player.current?.kind == .video, player.isPlaying else { return false }
                switch player.settings.controlsAutoHide {
                case .always: break
                case .fullScreenOnly: guard ControlsVisibility.isFullScreen else { return false }
                case .never: return false
                }
                // VoiceOver users need the controls where they are.
                return !NSWorkspace.shared.isVoiceOverEnabled && !ControlsVisibility.isShowingPopoverOrSheet
            }
            controls.delay = { [player] in .seconds(player.settings.controlsHideDelay) }
        }
        .onChange(of: player.isPlaying) { controls.activity() }
        .onChange(of: navigation.screen) { controls.activity() }
        .onChange(of: player.current) { controls.activity() }
        .ignoresSafeArea()
        .font(.inter(14))
        .foregroundStyle(Theme.textPrimary)
        .task { await library.scan() }
        .onAppear { KeyShortcutMonitor.install(player: player, navigation: navigation) }
        .background(WindowReader { KeyShortcutMonitor.playerWindow = $0 })
        .onChange(of: player.current) { _, item in
            if item == nil { navigation.screen = .library }
        }
        // Recordings land in Movies, so show them in Videos.
        .onChange(of: player.savedRecording) { _, url in
            if url != nil { library.rescan() }
        }
        .sheet(isPresented: Bindable(navigation).isCustomizingControlBar) {
            CustomizeControlBarSheet()
        }
        .playlistExporter(navigation)
        .sheet(item: Bindable(navigation).subtitleRequest) { request in
            AddSubtitlesSheet(request: request)
        }
        .sheet(item: Binding(get: { dialogs.current }, set: { if $0 == nil { dialogs.dismiss() } })) { dialog in
            VLCDialogSheet(dialog: dialog)
        }
        .dropDestination(for: URL.self) { urls, _ in
            let items = urls.compactMap { MediaItem(url: $0) }
            guard let first = items.first else { return false }
            player.play(first, in: items)
            navigation.screen = .player
            return true
        }
    }
}

// MARK: - Top bar

private struct TopBar: View {
    @Environment(PlayerController.self) private var player
    @Environment(Navigation.self) private var navigation
    /// In full screen the traffic lights are hidden, so the row needs no room for them and
    /// is centred in the bar instead of lined up with them.
    @State private var isFullScreen = false

    var body: some View {
        ZStack {
            Text(title)
                .font(.inter(14))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: 600)
                .accessibilityIdentifier("topbar.title")

            HStack(spacing: 7) {
                // Room for the window's traffic-light buttons, or the same margin as on the right.
                Color.clear.frame(width: isFullScreen ? 7 : 64, height: 1)
                AppMark()
                // The Figma's "…" app menu is the macOS menu bar here (File › Open, Playback).

                if navigation.screen == .player {
                    IconButton("sidebar.left", label: "Show Library") {
                        navigation.screen = .library
                    }
                    Rectangle().fill(Theme.separator).frame(width: 1, height: 16)
                    if let folder = player.current?.folderName {
                        Label(folder, systemImage: "folder")
                            .labelStyle(.titleAndIcon)
                            .font(.inter(14))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                IconButton(isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                           label: isFullScreen ? "Exit Full Screen" : "Enter Full Screen") {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                }
                .accessibilityIdentifier("topbar.fullScreen")
                .padding(.trailing, 14)
            }
        }
        .frame(height: isFullScreen ? Theme.topBarHeight : Theme.titleRowHeight)
        .frame(height: Theme.topBarHeight, alignment: .top)
        .background(Theme.bar.opacity(0.95))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("topbar")
        // "Will" rather than "did", so the bar changes as the full-screen animation starts.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { _ in
            isFullScreen = false
        }
    }

    private var title: String {
        guard let current = player.current else { return "Cone Player" }
        return player.displayTitle.isEmpty ? current.title : player.displayTitle
    }
}

/// Cone Player's mark: the cone from the app icon, a sideways cone that doubles as a
/// play button (deliberately unlike VLC's traffic cone, which is VideoLAN's trademark).
struct AppMark: View {
    var body: some View {
        Image("ConeMark")
            .resizable()
            .scaledToFit()
            .frame(width: 20, height: 20)
            .padding(.horizontal, 6)
            .accessibilityHidden(true)
    }
}

/// A 24pt line icon in a 30×28 hit area, as used throughout the Figma.
struct IconButton: View {
    let systemName: String
    let label: LocalizedStringKey
    var tint: Color = Theme.textSecondary
    let action: () -> Void

    init(_ systemName: String, label: LocalizedStringKey, tint: Color = Theme.textSecondary, action: @escaping () -> Void) {
        self.systemName = systemName
        self.label = label
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(tint)
                .frame(width: 30, height: 28)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The cone beside the traffic lights in the library's header, or at the edge in full
/// screen, where the traffic lights are hidden.
private struct HeaderMark: View {
    @State private var isFullScreen = false

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: isFullScreen ? 14 : 71, height: 1)
            AppMark()
        }
        .frame(height: isFullScreen ? Theme.headerHeight : Theme.titleRowHeight)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { _ in
            isFullScreen = false
        }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @Environment(Navigation.self) private var navigation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(LibrarySection.allCases) { section in
                row(section.title, systemImage: section.systemImage, isSelected: navigation.section == section) {
                    navigation.section = section
                }
            }
            row(L("Add item"), systemImage: "plus", isSelected: false) {
                navigation.isImporting = true
            }
            Spacer()
        }
        .padding(6)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.panel.opacity(0.95), in: .rect(cornerRadius: 6))
        .padding(8)
        .frame(width: Theme.sidebarWidth)
    }

    private func row(_ title: String, systemImage: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                // As in Settings' sidebar.
                Image(systemName: systemImage)
                    .font(.system(size: 16))
                    .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
                    .frame(width: 32, height: 32)
                Text(title)
                    .foregroundStyle(isSelected ? Theme.selectedText : Theme.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(4)
            .background(isSelected ? Theme.selectedFill : .clear, in: .rect(cornerRadius: 2))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sidebar.\(title)")
    }
}

// MARK: - Keyboard shortcuts

/// Handles shortcuts that aren't menu shortcuts: those without ⌘ or ⌃ (Space, F), which
/// a menu would take even while typing in the search field, and Toggle Full Screen,
/// which has no menu item of ours. Ignored while text is being edited or a shortcut is
/// being recorded.
@MainActor
enum KeyShortcutMonitor {
    private static var monitor: Any?
    /// Set while Settings records a new shortcut, so the key isn't also acted on.
    static var isRecording = false
    /// The player window; keys pressed in Settings or a sheet aren't shortcuts here.
    static weak var playerWindow: NSWindow?

    static func install(player: PlayerController, navigation: Navigation) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let shortcut = Shortcut(event: event)
            let window = event.window
            let handled = MainActor.assumeIsolated {
                guard !isRecording, window != nil, window === playerWindow,
                      !(NSApp.keyWindow?.firstResponder is NSText), let shortcut,
                      let action = player.settings.shortcuts.keyMonitorAction(for: shortcut)
                else { return false }
                perform(action, player: player, navigation: navigation)
                return true
            }
            return handled ? nil : event
        }
    }

    static func perform(_ action: ShortcutAction, player: PlayerController, navigation: Navigation) {
        switch action {
        case .playPause: player.togglePlayPause()
        case .stop:
            player.stop()
            navigation.screen = .library
        case .next: player.next()
        case .previous: player.previous()
        case .jumpForward: player.jumpForward()
        case .jumpBack: player.jumpBack()
        case .repeatMode: player.cycleRepeatMode()
        case .shuffle: player.toggleShuffle()
        case .volumeUp: player.volumeUp()
        case .volumeDown: player.volumeDown()
        case .mute: player.toggleMute()
        case .record: if player.current != nil { player.toggleRecording() }
        case .toggleFullScreen: (NSApp.mainWindow ?? NSApp.keyWindow)?.toggleFullScreen(nil)
        case .showLibrary: navigation.screen = .library
        case .showPlayer: if player.current != nil { navigation.screen = .player }
        case .find:
            navigation.screen = .library
            navigation.isSearchFocused = true
        case .openFile: navigation.isImporting = true
        case .openStream: navigation.isOpeningStream = true
        }
    }
}

/// Hands over the window a view is in, once it's in one.
private struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { if let window = view.window { found(window) } }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window { found(window) }
    }
}
