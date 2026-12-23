import SwiftUI

struct RootView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MediaLibrary.self) private var library
    @Environment(Navigation.self) private var navigation
    @Environment(DialogCenter.self) private var dialogs
    @State private var controls = ControlsVisibility()

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
                .opacity(controls.isHidden ? 0 : 1)
                .allowsHitTesting(!controls.isHidden)
                .accessibilityHidden(controls.isHidden)
                .onHover { controls.pointer(isOver: "top", $0) }
            ZStack(alignment: .bottomTrailing) {
                switch navigation.screen {
                case .library:
                    HStack(spacing: 0) {
                        Sidebar()
                        LibraryScreen()
                    }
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
        .onAppear { SpaceBarMonitor.install(player: player) }
        .onChange(of: player.current) { _, item in
            if item == nil { navigation.screen = .library }
        }
        // Recordings land in Movies, so show them in Videos.
        .onChange(of: player.savedRecording) { _, url in
            if url != nil { library.rescan() }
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
    let label: String
    var tint: Color = Theme.textSecondary
    let action: () -> Void

    init(_ systemName: String, label: String, tint: Color = Theme.textSecondary, action: @escaping () -> Void) {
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

// MARK: - Sidebar

private struct Sidebar: View {
    @Environment(Navigation.self) private var navigation

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(LibrarySection.allCases) { section in
                row(section.rawValue, systemImage: section.systemImage, isSelected: navigation.section == section) {
                    navigation.section = section
                }
            }
            row("Add item", systemImage: "plus", isSelected: false) {
                navigation.isImporting = true
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.panel, in: .rect(cornerRadius: 6))
        .padding(8)
        .frame(width: Theme.sidebarWidth)
    }

    private func row(_ title: String, systemImage: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 14))
                    .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
                    .frame(width: 30, height: 32)
                Text(title)
                    .font(.inter(14, isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Theme.textBright : Theme.textSecondary)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sidebar.\(title)")
    }
}

// MARK: - Space bar

/// Space toggles play/pause unless a text field is being edited. A menu shortcut
/// can't do this: it would swallow spaces typed into the search field.
@MainActor
enum SpaceBarMonitor {
    private static var monitor: Any?

    static func install(player: PlayerController) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard event.keyCode == 49, modifiers.isEmpty else { return event }
            let handled = MainActor.assumeIsolated {
                guard !(NSApp.keyWindow?.firstResponder is NSText) else { return false }
                player.togglePlayPause()
                return true
            }
            return handled ? nil : event
        }
    }
}
