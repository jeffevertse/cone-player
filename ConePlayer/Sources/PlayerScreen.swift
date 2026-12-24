import SwiftUI

struct PlayerScreen: View {
    @Environment(PlayerController.self) private var player
    @Environment(ControlsVisibility.self) private var controls

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch player.current?.kind {
                case .video:
                    VideoSurface(player: player)
                case .audio:
                    MusicView()
                case nil:
                    Color.black
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .contextMenu { PlayerContextMenu() }
            .overlay(alignment: .bottom) {
                if let message = player.errorMessage {
                    MessageBanner(text: message)
                        .padding(.bottom, 24)
                } else if let recording = player.savedRecording {
                    RecordingBanner(url: recording)
                        .padding(.bottom, 24)
                } else if let offer = player.resumeOffer {
                    ResumeBanner(time: offer)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.25), value: player.resumeOffer)

            ControlBar()
                .opacity(controls.isHidden ? 0 : 1)
                .allowsHitTesting(!controls.isHidden)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("controlbar")
                .accessibilityHidden(controls.isHidden)
                .onHover { controls.pointer(isOver: "bottom", $0) }
        }
    }
}

/// "Player – Music": blurred artwork behind a large rounded cover and the track title.
private struct MusicView: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.height - 240, proxy.size.width - 120, 738)
            ZStack {
                Theme.bar
                cover
                    .aspectRatio(contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .blur(radius: 60)
                    .opacity(0.45)
                    .clipped()

                VStack(spacing: 0) {
                    Spacer(minLength: 40)
                    cover
                        .aspectRatio(1, contentMode: .fit)
                        .frame(width: max(side, 160), height: max(side, 160))
                        .background(Theme.well)
                        .clipShape(.rect(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.6), radius: 40, y: 20)
                    Spacer(minLength: 40)
                    Text(player.displayTitle)
                        .font(.inter(24, .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, 40)
                    Spacer(minLength: 40)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var cover: some View {
        if let artwork = player.artwork {
            Image(nsImage: artwork).resizable()
        } else {
            ZStack {
                Theme.well
                ForEach([0.3, 0.5, 0.7], id: \.self) { scale in
                    Circle()
                        .strokeBorder(Theme.separator.opacity(1.2 - scale), lineWidth: 1.5)
                        .scaleEffect(scale)
                }
            }
        }
    }
}

/// The Figma's "You've watched till …" banner, shown when a file was stopped part-way.
private struct ResumeBanner: View {
    let time: Duration
    @Environment(PlayerController.self) private var player

    var body: some View {
        HStack(spacing: 24) {
            Text("You’ve watched till \(time.clockString) already.")
                .font(.inter(16))
                .foregroundStyle(Theme.textBright)
            Button { player.acceptResume() } label: {
                Text("Continue Watching")
                    .font(.inter(14, .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 8)
                    .frame(height: 32)
                    .background(Theme.accent, in: .rect(cornerRadius: 6))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .keyboardShortcut(.defaultAction)
            Button { player.dismissResume() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 20, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .accessibilityLabel("Start from the Beginning")
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .background(Theme.panel.opacity(0.95), in: .rect(cornerRadius: 16))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
    }
}

/// Same pill as the resume banner, for messages without an action.
private struct MessageBanner: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.inter(15))
            .foregroundStyle(Theme.textBright)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Theme.panel.opacity(0.95), in: .rect(cornerRadius: 16))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
            .padding(.horizontal, 40)
    }
}

/// "Saved recording" with Show in Finder, after a recording stops.
private struct RecordingBanner: View {
    let url: URL
    @Environment(PlayerController.self) private var player

    var body: some View {
        HStack(spacing: 20) {
            Label("Saved recording “\(url.lastPathComponent)”", systemImage: "record.circle")
                .font(.inter(15))
                .foregroundStyle(Theme.textBright)
                .lineLimit(1)
                .truncationMode(.middle)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } label: {
                Text("Show in Finder")
                    .font(.inter(14, .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Theme.accent, in: .rect(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            Button { player.dismissSavedRecording() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 20, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .background(Theme.panel.opacity(0.95), in: .rect(cornerRadius: 16))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
        .padding(.horizontal, 40)
        .task(id: url) {
            try? await Task.sleep(for: .seconds(8))
            player.dismissSavedRecording()
        }
    }
}

/// The Figma's right-click menu on the video or cover: transport, then submenus for
/// playback, video, audio and subtitles.
private struct PlayerContextMenu: View {
    @Environment(PlayerController.self) private var player
    @Environment(FavoritesStore.self) private var favorites
    @Environment(AudioTrackStore.self) private var audioTracksStore
    @Environment(Navigation.self) private var navigation
    @Environment(ControlsVisibility.self) private var controls

    private static let speeds: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2]

    var body: some View {
        @Bindable var settings = player.settings
        Button(player.isPlaying ? "Pause" : "Play") { player.togglePlayPause() }
        Button("Stop") {
            player.stop()
            navigation.screen = .library
        }
        Button("Previous") { player.previous() }
        Button("Next") { player.next() }
            .disabled(!player.hasNext)
        Button(player.isRecording ? "Stop Recording" : "Start Recording") { player.toggleRecording() }
        if let current = player.current {
            Button(favorites.contains(current) ? "Remove from Favorites" : "Add to Favorites") { favorites.toggle(current) }
        }
        Divider()

        Menu("Playback") {
            Button("Jump Forward \(settings.jumpInterval)s") { player.jumpForward() }
            Button("Jump Back \(settings.jumpInterval)s") { player.jumpBack() }
            Divider()
            Picker("Speed", selection: $settings.playbackRate) {
                ForEach(Self.speeds, id: \.self) { speed in
                    Text(speed == 1 ? "Normal" : "\(speed.formatted())×").tag(speed)
                }
            }
        }
        if player.current?.kind == .video {
            Menu("Video") {
                Picker("Fit", selection: $settings.videoFit) {
                    ForEach(SettingsStore.VideoFit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
                Divider()
                Button("Toggle Full Screen") { NSApp.keyWindow?.toggleFullScreen(nil) }
            }
        }
        Menu("Audio") {
            trackToggles(player.audioTracks, empty: "No Audio Tracks") { player.selectAudioTrack($0) }
            if let current = player.current, current.kind == .video, !current.isStream {
                Button("Add Audio Track…") { audioTracksStore.chooseFiles(for: current, player: player) }
            }
            Divider()
            Button(player.isMuted ? "Unmute" : "Mute") { player.toggleMute() }
            Button("Volume Up") { player.volumeUp() }
            Button("Volume Down") { player.volumeDown() }
        }
        if player.current?.kind == .video {
            Menu("Subtitles") {
                Toggle("Off", isOn: .init(
                    get: { !player.subtitleTracks.contains(where: \.isSelected) },
                    set: { _ in player.selectSubtitleTrack(nil) }
                ))
                trackToggles(player.subtitleTracks, empty: "No Subtitle Tracks") { player.selectSubtitleTrack($0) }
                if let current = player.current, !current.isStream {
                    Divider()
                    Button("Add Subtitle File…") {
                        navigation.subtitleRequest = SubtitleRequest(videos: [current], place: current.folderName)
                    }
                }
            }
        }
        Divider()
        if player.current?.kind == .video {
            Button("Hide Controls") { controls.hideNow() }
                .disabled(!player.isPlaying)
        }
        Button("Show Library") { navigation.screen = .library }
        Button("Open File…") { navigation.isImporting = true }
        SettingsLink { Text("Settings…") }
    }

    @ViewBuilder private func trackToggles(
        _ tracks: [PlayerController.Track], empty: String, select: @escaping (String) -> Void
    ) -> some View {
        if tracks.isEmpty {
            Text(empty)
        }
        ForEach(tracks) { track in
            Toggle(track.name, isOn: .init(get: { track.isSelected }, set: { _ in select(track.id) }))
        }
    }
}
