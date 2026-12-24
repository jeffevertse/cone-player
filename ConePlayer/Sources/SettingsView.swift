import SwiftUI

/// The Settings window (⌘,), built to the Figma's "Settings – …" frames.
struct SettingsView: View {
    enum Pane: String, CaseIterable, Identifiable, Codable {
        case profiles = "Profiles"
        case interface = "Interface"
        case privacy = "Privacy"
        case controls = "Controls"
        case updates = "Updates"
        case playback = "Playback"
        case video = "Video"
        case audio = "Audio"
        case subtitles = "Subtitles"
        case library = "Library"
        case network = "Network"
        case performance = "Performance"
        case recording = "Recording"

        var id: Self { self }

        /// Sidebar group, as in the Figma: App, Media, System.
        var group: String {
            switch self {
            case .profiles, .interface, .privacy, .controls, .updates: "App"
            case .playback, .video, .audio, .subtitles, .library: "Media"
            case .network, .performance, .recording: "System"
            }
        }

        @MainActor var title: String {
            switch self {
            case .profiles: L("Profiles")
            case .interface: L("Interface")
            case .privacy: L("Privacy")
            case .controls: L("Keyboard Shortcuts")
            case .updates: L("Updates")
            case .library: L("Library")
            case .performance: L("Performance")
            case .recording: L("Recording")
            case .playback: L("Playback Preferences")
            case .video: L("Video Defaults")
            case .audio: L("Audio Defaults")
            case .subtitles: L("Subtitle Defaults")
            case .network: L("Network")
            }
        }

        /// The sidebar's shorter name.
        @MainActor var name: String {
            switch self {
            case .profiles: L("Profiles")
            case .interface: L("Interface")
            case .privacy: L("Privacy")
            case .controls: L("Controls")
            case .updates: L("Updates")
            case .playback: L("Playback")
            case .video: L("Video")
            case .audio: L("Audio")
            case .subtitles: L("Subtitles")
            case .library: L("Library")
            case .network: L("Network")
            case .performance: L("Performance")
            case .recording: L("Recording")
            }
        }

        @MainActor var groupTitle: String {
            switch group {
            case "App": L("App")
            case "Media": L("Media")
            default: L("System")
            }
        }

        var systemImage: String {
            switch self {
            case .profiles: "person.crop.circle"
            case .interface: "cursorarrow"
            case .privacy: "hand.raised"
            case .controls: "keyboard"
            case .updates: "arrow.triangle.2.circlepath"
            case .library: "folder"
            case .performance: "gauge.with.dots.needle.67percent"
            case .recording: "record.circle"
            case .playback: "play"
            case .video: "film"
            case .audio: "waveform"
            case .subtitles: "captions.bubble"
            case .network: "dot.radiowaves.left.and.right"
            }
        }
    }

    @AppStorage("settingsPane") private var pane: Pane = .playback

    var body: some View {
        VStack(spacing: 0) {
            // Header: traffic lights sit over the left part, page title over the content.
            HStack(spacing: 0) {
                Color.clear.frame(width: 216)
                Text(pane.title)
                    .accessibilityIdentifier("settings.title")
                    .font(.inter(16))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.leading, 24)
                Spacer()
            }
            .frame(height: Theme.headerHeight)
            .background(Theme.settingsHeader)
            .overlay(alignment: .bottom) { Theme.barStroke.frame(height: 1) }

            HStack(spacing: 0) {
                sidebar
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        switch pane {
                        case .profiles: ProfilesPane()
                        case .interface: InterfacePane()
                        case .privacy: PrivacyPane()
                        case .controls: ControlsPane()
                        case .updates: UpdatesPane()
                        case .library: LibraryPane()
                        case .performance: PerformancePane()
                        case .recording: RecordingPane()
                        case .playback: PlaybackPane()
                        case .video: VideoPane()
                        case .audio: AudioPane()
                        case .subtitles: SubtitlesPane()
                        case .network: NetworkPane()
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.never)
            }
        }
        .frame(width: 1048)
        // Tall enough for the whole sidebar (12 panes); taller content would be centred and
        // push the header under the window's top edge.
        .frame(minHeight: 820, maxHeight: .infinity, alignment: .top)
        .background(Theme.canvas)
        .ignoresSafeArea()
        .containerBackground(Theme.canvas, for: .window)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .tint(Theme.accent)
        .font(.inter(14))
        .foregroundStyle(Theme.textSecondary)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Pane.allCases) { item in
                if item == Pane.allCases.first(where: { $0.group == item.group }) {
                    Text(item.groupTitle)
                        .foregroundStyle(Theme.textMuted)
                        .padding(.horizontal, 10)
                        .frame(height: 33, alignment: .center)
                }
                let isSelected = pane == item
                Button { pane = item } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 16))
                            .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
                            .frame(width: 32, height: 32)
                        Text(item.name)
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
                .accessibilityIdentifier("settings.\(item.rawValue)")
            }
            Spacer()
        }
        .padding(6)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.panel.opacity(0.95), in: .rect(cornerRadius: 6))
        .padding(8)
        .frame(width: 216)
    }
}

// MARK: - Panes

/// Settings › Profiles: switch, rename, delete and add profiles. Every other pane edits the
/// current profile.
private struct ProfilesPane: View {
    @Environment(SettingsStore.self) private var settings
    @State private var isCreating = false
    @State private var renaming: SettingsStore.Profile?
    @State private var newName = ""
    @State private var deleting: SettingsStore.Profile?

    var body: some View {
        SettingsSection("Profiles") {
            Text("Each profile keeps its own settings: playback, audio, video, subtitles, effects, interface, control bar and keyboard shortcuts. Recent, resume points and playlists are shared. The other panes change the current profile.")
                .font(.inter(13))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 12)
            VStack(spacing: 2) {
                ForEach(settings.profiles) { profile in
                    row(profile)
                }
            }
            Button("New Profile…") { isCreating = true }
                .accessibilityIdentifier("profiles.new")
                .padding(.top, 12)
        }
        .sheet(isPresented: $isCreating) { NewProfileSheet() }
        .alert("Rename Profile", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Rename") {
                if let renaming { settings.renameProfile(renaming.id, to: newName) }
                renaming = nil
            }
        }
        .confirmationDialog(
            "Delete “\(deleting?.name ?? "")”?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { profile in
            Button("Delete Profile", role: .destructive) { settings.deleteProfile(profile.id) }
                .accessibilityIdentifier("profiles.confirmDelete")
        } message: { _ in
            Text("Its settings are deleted. Recent, resume points and playlists aren't affected.")
        }
    }

    private func row(_ profile: SettingsStore.Profile) -> some View {
        let isCurrent = profile.id == settings.activeProfileID
        return HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .foregroundStyle(Theme.accentText)
                .opacity(isCurrent ? 1 : 0)
                .accessibilityHidden(true)
            Text(profile.name)
                .foregroundStyle(isCurrent ? Theme.textPrimary : Theme.textSecondary)
            if isCurrent {
                Text("Current")
                    .font(.inter(12))
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            if !isCurrent {
                Button("Switch To") { settings.switchToProfile(profile.id) }
                    .accessibilityIdentifier("profiles.switch.\(profile.name)")
            }
            Button("Rename…") {
                newName = profile.name
                renaming = profile
            }
            .accessibilityIdentifier("profiles.rename.\(profile.name)")
            Button("Delete…", role: .destructive) { deleting = profile }
                .disabled(isCurrent)
                .help(isCurrent ? "Switch to another profile to delete this one." : "Delete this profile and its settings.")
                .accessibilityIdentifier("profiles.delete.\(profile.name)")
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(isCurrent ? Theme.selectedFill : Theme.panel, in: .rect(cornerRadius: 4))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profiles.row.\(profile.name)")
    }
}

private struct PlaybackPane: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Startup") {
            SettingsRow("Continue where you left off", info: "For files you stopped part-way through.") {
                Dropdown(
                    selection: $settings.resumeMode,
                    options: SettingsStore.ResumeMode.allCases.map { ($0, $0.title) },
                    label: "Continue where you left off"
                )
            }
            SettingsRow("Default playback speed", info: "Applies to everything you play.") {
                NotchedSlider(
                    value: $settings.playbackRate,
                    stops: [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2],
                    label: { $0.formatted(.number.locale(Loc.shared.locale)) },
                    accessibilityLabel: "Default playback speed"
                )
            }
        }
        SettingsSection("Seeking") {
            SettingsRow("Jump interval", info: "How far the jump buttons and ⌘← / ⌘→ move.") {
                SegmentedValues(selection: $settings.jumpInterval, options: [5, 10, 15, 30]) { "\($0)s" }
            }
        }
        SettingsSection("Order") {
            SettingsRow("Play next item when one finishes", info: "Continue with the next file in the list.") {
                OnOffToggle(isOn: $settings.autoPlayNext, label: "Play next item when one finishes")
            }
        }
    }
}

private struct AudioPane: View {
    @Environment(SettingsStore.self) private var settings
    @State private var isEqualizerOpen = true

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Tracks & Languages") {
            SettingsRow("Preferred language", info: "Used when a file has more than one audio track.") {
                LanguageDropdown(code: $settings.preferredAudioLanguage, label: "Preferred audio language")
            }
        }
        SettingsSection("Volume") {
            SettingsRow("Volume", info: "Cone Player's volume control is your Mac's volume, so the keyboard's volume keys, Control Center and the menu bar all move it.") {
                Text("Follows your Mac's volume")
                    .foregroundStyle(Theme.textMuted)
                    .accessibilityIdentifier("settings.volume.follows")
            }
            SettingsRow("Volume step", info: "How much ⌘↑ / ⌘↓ and scrolling over the volume control change your Mac's volume.") {
                StepperField(
                    value: Binding(get: { Double(settings.volumeStep) }, set: { settings.volumeStep = Int($0) }),
                    step: 1,
                    range: 1...25,
                    format: { "\(Int($0))%" },
                    label: "Volume step"
                )
            }
        }
        SettingsSection("Sync") {
            SettingsRow("Audio delay", info: "Positive values play the sound later.") {
                DelayField(milliseconds: $settings.audioDelay, step: 50, label: "Audio delay")
            }
        }
        SettingsSection("Effects") {
            SettingsRow("Equalizer", info: "VLC's 10-band equalizer.") {
                OnOffToggle(isOn: $settings.isEqualizerEnabled, label: "Equalizer")
            }
            SettingsRow("Equalizer preset", info: "Loads one of VLC's presets into the bands.") {
                Dropdown(
                    selection: Binding(
                        get: { settings.equalizerPreset ?? -1 },
                        set: { if $0 >= 0 { settings.applyEqualizerPreset($0) } else { settings.resetEqualizer() } }
                    ),
                    options: [(-1, L("None"))] + Equalizer.presetNames.enumerated().map { ($0.offset, $0.element) },
                    label: "Equalizer preset"
                )
            }
            EqualizerPanel(isOpen: $isEqualizerOpen)
                .padding(.top, 5)
                .disabled(!settings.isEqualizerEnabled)
                .opacity(settings.isEqualizerEnabled ? 1 : 0.5)
        }
    }
}

private struct VideoEffectsSection: View {
    @Binding var effects: VideoEffects
    var body: some View {
        SettingsSection("Effects") {
            SettingsRow("Negate colors", info: "Shows the video as a negative. Changing it while a video plays restarts VLC, so the picture blinks once.") {
                OnOffToggle(isOn: $effects.negatesColors, label: "Negate colors")
            }
        }
    }
}

private struct SubtitlesPane: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Tracks & Languages") {
            SettingsRow("Preferred language", info: "Turns on subtitles in this language when a file has them.") {
                LanguageDropdown(code: $settings.preferredSubtitleLanguage, label: "Preferred subtitle language")
            }
        }
        SettingsSection("Appearance") {
            SettingsRow("Font size", info: "Relative to VLC's default subtitle size.") {
                NotchedSlider(
                    value: $settings.subtitleScale,
                    stops: [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2],
                    label: { $0.formatted(.percent.locale(Loc.shared.locale)) },
                    accessibilityLabel: "Subtitle font size"
                )
            }
        }
        SettingsSection("Sync") {
            SettingsRow("Subtitle delay", info: "Positive values show subtitles later.") {
                DelayField(milliseconds: $settings.subtitleDelay, step: 100, label: "Subtitle delay")
            }
        }
    }
}

private struct InterfacePane: View {
    @Environment(SettingsStore.self) private var settings
    @State private var isCustomizing = false

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Language") {
            SettingsRow("Language", info: "Changes at once. The menu bar follows the next time Cone Player opens.") {
                Dropdown(
                    selection: Binding(get: { Loc.shared.language }, set: { Loc.shared.set($0) }),
                    options: AppLanguage.allCases.map { ($0, $0.name) },
                    label: "Language"
                )
                .accessibilityIdentifier("settings.language")
            }
        }
        SettingsSection("Appearance") {
            SettingsRow("Theme", info: "Dark is the original design; System follows macOS.") {
                SegmentedValues(selection: $settings.appearance, options: SettingsStore.Appearance.allCases) { $0.title }
            }
            SettingsRow("Accent color", info: "Buttons, progress and highlights. Orange is the original design.") {
                AccentSwatches(selection: $settings.accentColor)
            }
        }
        SettingsSection("Library") {
            SettingsRow("Start screen", info: "What the library shows when Cone Player opens.") {
                Dropdown(
                    selection: $settings.startScreen,
                    options: LibrarySection.allCases.map { ($0, $0.title) },
                    label: "Start screen"
                )
            }
            SettingsRow("Layout", info: "Grid with thumbnails, or a compact list.") {
                SegmentedValues(selection: $settings.libraryLayout, options: SettingsStore.LibraryLayout.allCases) { $0.title }
            }
        }
        SettingsSection("Player") {
            SettingsRow("Show miniplayer while browsing", info: "Keeps what's playing visible in the corner of the library.") {
                OnOffToggle(isOn: $settings.showsMiniplayer, label: "Show miniplayer while browsing")
            }
            SettingsRow("Hide the controls", info: "While a video plays and the pointer rests. Move the pointer to bring them back.") {
                Dropdown(
                    selection: $settings.controlsAutoHide,
                    options: SettingsStore.ControlsAutoHide.allCases.map { ($0, $0.title) },
                    label: "Hide the controls"
                )
            }
            SettingsRow("Hide after", info: "How long the pointer rests first.") {
                SegmentedValues(selection: $settings.controlsHideDelay, options: [2, 3, 5, 10]) { "\($0)s" }
            }
            .disabled(settings.controlsAutoHide == .never)
            SettingsRow("Control bar", info: "Choose one or two rows and which buttons it shows. Also in View › Customize Control Bar.") {
                Button("Customize…") { isCustomizing = true }
                    .accessibilityIdentifier("settings.customizeControlBar")
            }
        }
        .sheet(isPresented: $isCustomizing) { CustomizeControlBarSheet() }
    }
}

/// Settings › Updates: version, last check, automatic checks, Check for Updates.
private struct UpdatesPane: View {
    @Environment(UpdateController.self) private var updates

    var body: some View {
        @Bindable var updates = updates
        SettingsSection("Updates") {
            SettingsRow("Version", info: "Cone Player checks a signed update feed and asks before installing.") {
                Text(UpdateController.versionDescription)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
            }
            if updates.isAvailable {
                SettingsRow("Check automatically", info: "Looks for a new version once a day.") {
                    OnOffToggle(isOn: $updates.automaticallyChecksForUpdates, label: "Check for updates automatically")
                        .accessibilityIdentifier("settings.updates.automatic")
                }
                SettingsRow("Last checked", info: "When Cone Player last looked for a new version.") {
                    HStack(spacing: 14) {
                        Text(updates.lastUpdateCheckDate.map { $0.formatted(.relative(presentation: .named).locale(Loc.shared.locale)) } ?? L("Never"))
                            .foregroundStyle(Theme.textMuted)
                        Button("Check for Updates…") { updates.checkForUpdates() }
                            .buttonStyle(.plain)
                            .foregroundStyle(updates.canCheckForUpdates ? Theme.accentText : Theme.textMuted)
                            .focusEffectDisabled()
                            .disabled(!updates.canCheckForUpdates)
                            .accessibilityIdentifier("settings.updates.check")
                    }
                }
            } else {
                SettingsRow("Updates", info: "Turned off while testing.") {
                    Text("Off")
                        .foregroundStyle(Theme.textMuted)
                        .accessibilityIdentifier("settings.updates.off")
                }
            }
        }
    }
}

private struct VideoPane: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Display") {
            SettingsRow("Fit", info: "How video is scaled to the window.") {
                Dropdown(
                    selection: $settings.videoFit,
                    options: SettingsStore.VideoFit.allCases.map { ($0, $0.title) },
                    label: "Fit"
                )
            }
            SettingsRow("Aspect ratio", info: "Override the file's aspect ratio.") {
                Dropdown(
                    selection: $settings.aspectRatio,
                    options: SettingsStore.aspectRatios.map { ($0, $0.isEmpty ? L("Default") : $0) },
                    label: "Aspect ratio"
                )
            }
            SettingsRow("Deinterlace", info: "Removes comb lines from interlaced video such as TV recordings.") {
                SegmentedValues(selection: $settings.deinterlace, options: SettingsStore.Deinterlace.allCases) { $0.title }
            }
        }
        SettingsSection("Colors") {
            SettingsRow("Adjust colors", info: "VLC's image adjust filter.") {
                HStack(spacing: 12) {
                    Button("Reset") { settings.resetColorAdjustments() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.textSecondary)
                        .focusEffectDisabled()
                    OnOffToggle(isOn: $settings.isColorAdjustEnabled, label: "Adjust colors")
                }
            }
            Group {
                SettingsRow("Brightness", info: "1 is unchanged.") {
                    ValueSlider(value: $settings.brightness, range: 0...2, label: "Brightness")
                }
                SettingsRow("Contrast", info: "1 is unchanged.") {
                    ValueSlider(value: $settings.contrast, range: 0...2, label: "Contrast")
                }
                SettingsRow("Saturation", info: "0 is black and white; 1 is unchanged.") {
                    ValueSlider(value: $settings.saturation, range: 0...3, label: "Saturation")
                }
                SettingsRow("Hue", info: "Rotates colors, in degrees.") {
                    ValueSlider(value: $settings.hue, range: -180...180, step: 1, label: "Hue")
                }
                SettingsRow("Gamma", info: "1 is unchanged.") {
                    ValueSlider(value: $settings.gamma, range: 0.01...10, label: "Gamma")
                }
            }
            .disabled(!settings.isColorAdjustEnabled)
            .opacity(settings.isColorAdjustEnabled ? 1 : 0.5)
        }
        VideoEffectsSection(effects: $settings.videoEffects)
    }
}

private struct NetworkPane: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Streaming") {
            SettingsRow("Network caching", info: "How much VLC buffers before playing a stream. More is smoother on slow connections, but starts later.") {
                NotchedSlider(
                    value: $settings.networkCaching,
                    stops: [300, 1000, 3000, 5000, 10000],
                    label: { ($0 / 1000).formatted(.number.locale(Loc.shared.locale)) + " s" },
                    accessibilityLabel: "Network caching"
                )
            }
        }
        SettingsSection("History") {
            SettingsRow("Keep streams in Recent", info: "Remember network streams you open in Recent and Network.") {
                OnOffToggle(isOn: $settings.keepsStreamsInRecent, label: "Keep streams in Recent")
            }
        }
    }
}

private struct LibraryPane: View {
    @Environment(MediaLibrary.self) private var library
    @State private var isChoosingFolder = false

    var body: some View {
        SettingsSection("Folders") {
            SettingsRow("Movies and Music", info: "Always included.") {
                Text("Included")
                    .foregroundStyle(Theme.textMuted)
            }
            ForEach(library.customFolders, id: \.path) { folder in
                SettingsRow(verbatim: MediaLibrary.name(of: folder), info: folder.path) {
                    Button("Remove") { library.removeFolder(folder) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accentText)
                        .focusEffectDisabled()
                }
            }
            HStack(spacing: 16) {
                Button { isChoosingFolder = true } label: {
                    Label("Add Folder…", systemImage: "plus")
                }
                Button { library.rescan() } label: {
                    Label(library.isScanning ? "Scanning…" : "Rescan", systemImage: "arrow.clockwise")
                }
                .disabled(library.isScanning)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accentText)
            .focusEffectDisabled()
            .padding(.top, 10)
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                urls.forEach(library.addFolder)
            }
        }
    }
}

private struct PrivacyPane: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(PlaybackHistory.self) private var history
    @State private var isConfirmingClear = false

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("History") {
            SettingsRow("Remember playback history", info: "Needed for Recent, Continue Watching and resuming where you left off.") {
                OnOffToggle(isOn: $settings.savesHistory, label: "Remember playback history")
            }
            SettingsRow("Playback history", info: "Positions and recently played files, stored only on this Mac.") {
                Button("Clear History…") { isConfirmingClear = true }
                    .buttonStyle(.plain)
                    .foregroundStyle(history.recentItems.isEmpty ? Theme.textMuted : Theme.accentText)
                    .focusEffectDisabled()
                    .disabled(history.recentItems.isEmpty)
            }
        }
        .confirmationDialog("Clear playback history?", isPresented: $isConfirmingClear) {
            Button("Clear History", role: .destructive) { history.clear() }
        } message: {
            Text("Recent and Continue Watching will be emptied, and files will start from the beginning. Playlists aren't affected.")
        }
    }
}

private struct PerformancePane: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        SettingsSection("Decoding") {
            SettingsRow("Hardware decoding", info: "Uses the Mac's video decoder (VideoToolbox). Turn off if a file shows glitches; software decoding uses more power. Applies to the next file you open.") {
                OnOffToggle(isOn: $settings.hardwareDecoding, label: "Hardware decoding")
            }
        }
    }
}

private struct RecordingPane: View {
    var body: some View {
        SettingsSection("Recordings") {
            SettingsRow("Save to", info: "Recordings appear in the library under Videos › Cone Player Recordings.") {
                HStack(spacing: 12) {
                    Text("Movies › Cone Player Recordings")
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Button("Show") {
                        let folder = PlayerController.recordingsFolder
                        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accentText)
                    .focusEffectDisabled()
                }
            }
            SettingsRow("How to record", info: "VLC copies the stream as it plays, without re-encoding, so a recording starts at the next keyframe (up to a few seconds later in some files).") {
                Text("Record button or ⌘R while playing")
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }
}

/// Settings › Controls: the keyboard shortcuts in use, with the Figma's "Edit Keyboard
/// Shortcuts" dialog and "Reset all shortcuts".
private struct ControlsPane: View {
    @Environment(SettingsStore.self) private var settings
    @State private var isEditing = false

    /// Shortcuts that can't be changed.
    private var fixed: [(String, String)] {
        [
            (L("Back / Forward in the library"), "⌘[  ⌘]"),
            (L("Settings"), "⌘,"),
            (L("Continue where you left off"), L("Return")),
            (L("Mac volume, mute, play / pause, next, previous"), L("Media keys")),
        ]
    }

    var body: some View {
        SettingsSection("Keyboard Shortcuts") {
            SettingsRow("Shortcuts", info: "Change any shortcut. Single keys like Space or F work whenever you're not typing.") {
                Button("Edit Keyboard Shortcuts…") { isEditing = true }
                    .accessibilityIdentifier("shortcuts.edit")
            }
            SettingsRow("Reset all shortcuts", info: "Back to Cone Player's own shortcuts.") {
                Button("Reset") { settings.shortcuts = ShortcutMap() }
                    .disabled(settings.shortcuts.isDefault)
                    .accessibilityIdentifier("shortcuts.reset")
            }
        }
        ForEach(ShortcutAction.Group.allCases, id: \.self) { group in
            SettingsSection(verbatim: group.title) {
                ForEach(ShortcutAction.allCases.filter { $0.group == group }) { action in
                    keyRow(action.title, settings.shortcuts.shortcut(for: action)?.displayString ?? L("None"))
                        .accessibilityIdentifier("shortcut.\(action.rawValue)")
                }
            }
        }
        SettingsSection("Other") {
            ForEach(fixed, id: \.0) { name, keys in keyRow(name, keys) }
        }
        .sheet(isPresented: $isEditing) {
            ShortcutsEditor(initial: settings.shortcuts) { settings.shortcuts = $0 }
        }
    }

    private func keyRow(_ name: String, _ keys: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            KeyCap(text: keys)
        }
        .frame(minHeight: 38)
        .accessibilityElement(children: .combine)
    }
}

private struct KeyCap: View {
    let text: String
    var isActive = false

    var body: some View {
        Text(text)
            .font(.inter(13, .medium).monospacedDigit())
            .foregroundStyle(isActive ? Theme.accentText : Theme.textPrimary)
            .padding(.horizontal, 10)
            .frame(minWidth: 60, minHeight: 28)
            .background(Theme.well, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(isActive ? Theme.accent : .clear))
    }
}

/// The Figma's "Keyboard Shortcuts" dialog: search, actions by group, a field per
/// shortcut that records the next key pressed, Cancel and Save.
private struct ShortcutsEditor: View {
    let onSave: (ShortcutMap) -> Void
    @State private var draft: ShortcutMap
    @State private var query = ""
    @State private var recording: ShortcutAction?
    @State private var note: String?
    @State private var monitor: Any?
    @Environment(\.dismiss) private var dismiss

    init(initial: ShortcutMap, onSave: @escaping (ShortcutMap) -> Void) {
        _draft = State(initialValue: initial)
        self.onSave = onSave
    }

    private func matches(_ action: ShortcutAction) -> Bool {
        guard !query.isEmpty else { return true }
        let text = action.title + " " + (draft.shortcut(for: action)?.displayString ?? "")
        return text.localizedCaseInsensitiveContains(query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Keyboard Shortcuts")
                .font(.inter(16, .medium))
                .foregroundStyle(Theme.textBright)
            TextField("Search Keyboard Shortcuts…", text: $query)
                .textFieldStyle(.plain)
                .font(.inter(14))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Theme.well, in: .rect(cornerRadius: 6))
                .accessibilityIdentifier("shortcuts.search")
            HStack {
                Text("Action")
                Spacer()
                Text("Shortcut").frame(width: 180, alignment: .leading)
            }
            .font(.inter(12))
            .foregroundStyle(Theme.textMuted)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(ShortcutAction.Group.allCases, id: \.self) { group in
                        let actions = ShortcutAction.allCases.filter { $0.group == group && matches($0) }
                        if !actions.isEmpty {
                            Text(group.title)
                                .font(.inter(13, .medium))
                                .foregroundStyle(Theme.textSecondary)
                                .padding(.top, 10)
                            ForEach(actions) { row($0) }
                        }
                    }
                }
            }
            .frame(height: 380)
            Text(note ?? L("Click a shortcut, then press the new keys. Esc cancels, ⌫ removes it."))
                .font(.inter(12))
                .foregroundStyle(note == nil ? Theme.textMuted : Theme.accentText)
                .accessibilityIdentifier("shortcuts.note")
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    onSave(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("shortcuts.save")
            }
            .disabled(recording != nil)
        }
        .padding(24)
        .frame(width: 560)
        .background(Theme.bar)
        .onDisappear(perform: stopRecording)
    }

    private func row(_ action: ShortcutAction) -> some View {
        HStack {
            Text(action.title)
                .font(.inter(14))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            HStack(spacing: 6) {
                Button { startRecording(action) } label: {
                    KeyCap(
                        text: recording == action ? L("Type shortcut…") : draft.shortcut(for: action)?.displayString ?? L("None"),
                        isActive: recording == action
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(action.title) shortcut")
                .accessibilityValue(draft.shortcut(for: action)?.displayString ?? L("None"))
                .accessibilityIdentifier("shortcut.edit.\(action.rawValue)")
                Button {
                    draft.reset(action)
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(.plain)
                .help("Use the default (\(action.defaultShortcut?.displayString ?? L("none")))")
                .accessibilityLabel("Reset \(action.title)")
                .opacity(draft.shortcut(for: action) == action.defaultShortcut ? 0 : 1)
                .disabled(draft.shortcut(for: action) == action.defaultShortcut)
            }
            .frame(width: 180, alignment: .leading)
        }
        .frame(minHeight: 34)
    }

    private func startRecording(_ action: ShortcutAction) {
        stopRecording()
        recording = action
        note = nil
        KeyShortcutMonitor.isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { record(event) }
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        guard let action = recording else { return }
        let plain = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        if event.keyCode == 53 {
            stopRecording()
        } else if event.keyCode == 51 && plain {
            draft.set(nil, for: action)
            stopRecording()
        } else if let shortcut = Shortcut(event: event) {
            if let displaced = draft.set(shortcut, for: action) {
                note = L("\(shortcut.displayString) was used for \(displaced.title), which now has none.")
            }
            stopRecording()
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
        KeyShortcutMonitor.isRecording = false
    }
}

// MARK: - Layout

private struct SettingsSection<Content: View>: View {
    let title: Text
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = Text(title)
        self.content = content()
    }

    init(verbatim title: String, @ViewBuilder content: () -> Content) {
        self.title = Text(verbatim: title)
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .font(.inter(16, .medium))
                .foregroundStyle(Theme.textBright)
                .padding(.top, 10)
                .frame(height: 39, alignment: .center)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// Label with an ⓘ hint on the left, a 320pt control on the right.
private struct SettingsRow<Control: View>: View {
    let title: Text
    let info: Text
    @ViewBuilder let control: Control

    init(_ title: LocalizedStringKey, info: LocalizedStringKey, @ViewBuilder control: () -> Control) {
        self.title = Text(title)
        self.info = Text(info)
        self.control = control()
    }

    init(verbatim title: String, info: String, @ViewBuilder control: () -> Control) {
        self.title = Text(verbatim: title)
        self.info = Text(verbatim: info)
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                title
                Image(systemName: "info.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.separator)
                    .help(info)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint(info)
            Spacer(minLength: 16)
            control
                .frame(width: 320, alignment: .trailing)
        }
        .padding(.vertical, 5)
        .frame(minHeight: 42)
    }
}

// MARK: - Controls

/// The Figma's ON/OFF block toggle (68×32).
private struct OnOffToggle: View {
    @Binding var isOn: Bool
    let label: LocalizedStringKey

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 3) {
                if isOn {
                    Text("ON")
                        .font(.inter(12))
                        .foregroundStyle(Theme.accentText)
                        .frame(width: 33, height: 26)
                        .background(Theme.accentWell, in: .rect(cornerRadius: 3))
                    RoundedRectangle(cornerRadius: 3).fill(Theme.accentDim).frame(width: 26, height: 26)
                } else {
                    RoundedRectangle(cornerRadius: 3).fill(Theme.separator).frame(width: 26, height: 26)
                    Text("OFF")
                        .font(.inter(12))
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 33, height: 26)
                }
            }
            .padding(3)
            .background(Theme.well, in: .rect(cornerRadius: 6))
            .contentShape(.rect)
            .animation(.snappy(duration: 0.15), value: isOn)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityRepresentation { Toggle(label, isOn: $isOn) }
    }
}

/// The Figma's dropdown: a 320×36 well with the current option and a chevron.
private struct Dropdown<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    let label: LocalizedStringKey
    @State private var isOpen = false

    var body: some View {
        Button { isOpen.toggle() } label: {
            HStack {
                Text(options.first { $0.0 == selection }?.1 ?? "")
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Theme.panel, in: .rect(cornerRadius: 4))
            .padding(2)
            .background(Theme.well, in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(label)
        .accessibilityValue(options.first { $0.0 == selection }?.1 ?? "")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(options, id: \.0) { value, title in
                        Button {
                            selection = value
                            isOpen = false
                        } label: {
                            Text(title)
                                .foregroundStyle(value == selection ? Theme.accentText : Theme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(value == selection ? Theme.accentWell : Theme.panel, in: .rect(cornerRadius: 4))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
            }
            .font(.inter(14))
            .frame(width: 316, height: min(CGFloat(options.count) * 34 + 4, 360))
            .background(Theme.well)
        }
    }
}

private struct LanguageDropdown: View {
    @Binding var code: String
    let label: LocalizedStringKey

    private static let codes = ["en", "nl", "de", "fr", "es", "it", "pt", "sv", "da", "no", "fi", "pl", "tr", "ru", "ar", "hi", "ja", "ko", "zh"]

    var body: some View {
        Dropdown(
            selection: $code,
            options: [("", L("Automatic"))] + Self.codes.map { ($0, Loc.shared.locale.localizedString(forLanguageCode: $0) ?? $0) },
            label: label
        )
    }
}

/// Notched slider from the Figma: dark well, dark-orange fill, tick marks, 8×24 thumb, stop labels.
private struct NotchedSlider: View {
    @Binding var value: Double
    let stops: [Double]
    let label: (Double) -> String
    let accessibilityLabel: LocalizedStringKey

    private var index: Int {
        stops.enumerated().min { abs($0.element - value) < abs($1.element - value) }?.offset ?? 0
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let width = proxy.size.width - 4
                let step = width / CGFloat(stops.count - 1)
                let x = 2 + step * CGFloat(index)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6).fill(Theme.well).frame(height: 16)
                    RoundedRectangle(cornerRadius: 4).fill(Theme.accentWell)
                        .frame(width: max(x - 2, 0), height: 12)
                        .offset(x: 2)
                    ForEach(1..<stops.count - 1, id: \.self) { i in
                        Rectangle()
                            .fill(i < index ? Theme.accentDim.opacity(0.6) : Theme.separator)
                            .frame(width: 1, height: 6)
                            .offset(x: 2 + step * CGFloat(i))
                    }
                    RoundedRectangle(cornerRadius: 4).fill(Theme.accentDim)
                        .frame(width: 8, height: 24)
                        .offset(x: min(max(x - 4, 0), proxy.size.width - 8))
                }
                .frame(height: 24)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let i = Int(((drag.location.x - 2) / step).rounded())
                    value = stops[min(max(i, 0), stops.count - 1)]
                })
            }
            .frame(height: 24)

            HStack(spacing: 0) {
                ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                    Text(label(stop))
                        .font(.inter(12))
                        .foregroundStyle(i == index ? Theme.textSecondary : Theme.textMuted)
                        .frame(maxWidth: .infinity, alignment: i == 0 ? .leading : i == stops.count - 1 ? .trailing : .center)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(label(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = stops[min(index + 1, stops.count - 1)]
            case .decrement: value = stops[max(index - 1, 0)]
            @unknown default: break
            }
        }
    }
}

/// Continuous version of the Figma's range control: well, dark-orange fill, 8×24 thumb,
/// with the value shown beside it.
private struct ValueSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.05
    let label: LocalizedStringKey

    private var fraction: Double { (value - range.lowerBound) / (range.upperBound - range.lowerBound) }

    var body: some View {
        HStack(spacing: 12) {
            GeometryReader { proxy in
                let width = proxy.size.width - 4
                let x = 2 + width * fraction
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6).fill(Theme.well).frame(height: 16)
                    RoundedRectangle(cornerRadius: 4).fill(Theme.accentWell)
                        .frame(width: max(x - 2, 0), height: 12)
                        .offset(x: 2)
                    RoundedRectangle(cornerRadius: 4).fill(Theme.accentDim)
                        .frame(width: 8, height: 24)
                        .offset(x: min(max(x - 4, 0), proxy.size.width - 8))
                }
                .frame(height: 24)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let f = min(max((drag.location.x - 2) / width, 0), 1)
                    let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
                    value = (raw / step).rounded() * step
                })
            }
            .frame(height: 24)
            Text(value, format: .number.precision(.fractionLength(step < 1 ? 2 : 0)))
                .font(.inter(13).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value.formatted(.number.precision(.fractionLength(2))))
        .accessibilityAdjustableAction { direction in
            let delta = (range.upperBound - range.lowerBound) / 20
            switch direction {
            case .increment: value = min(value + delta, range.upperBound)
            case .decrement: value = max(value - delta, range.lowerBound)
            @unknown default: break
            }
        }
    }
}

/// Side-by-side choices like the Figma's "Relative / Pixels" control.
private struct SegmentedValues<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    Text(title(option))
                        .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(isSelected ? Theme.accentWell : Theme.panel, in: .rect(cornerRadius: 4))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Theme.well, in: .rect(cornerRadius: 6))
    }
}

/// A − value + field in the Figma's field style, for small whole numbers.
private struct StepperField: View {
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String
    let label: LocalizedStringKey
    var cornerRadius: CGFloat = 6
    /// Called whenever the value is changed here (e.g. to select the row it sits in).
    var onEdit: () -> Void = {}

    var body: some View {
        HStack(spacing: 0) {
            Button { change(-step) } label: {
                Image(systemName: "minus").frame(width: 34, height: 32).contentShape(.rect)
            }
            .disabled(value <= range.lowerBound)
            .accessibilityLabel(Text("Decrease \(Text(label))"))
            Text(format(value))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
            Button { change(step) } label: {
                Image(systemName: "plus").frame(width: 34, height: 32).contentShape(.rect)
            }
            .disabled(value >= range.upperBound)
            .accessibilityLabel(Text("Increase \(Text(label))"))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .foregroundStyle(Theme.textSecondary)
        .background(Theme.well, in: .rect(cornerRadius: cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Theme.panel))
        .accessibilityElement(children: .contain)
        .accessibilityValue(format(value))
    }

    private func change(_ delta: Double) {
        value = min(max(value + delta, range.lowerBound), range.upperBound)
        onEdit()
    }
}

/// Text-field-style well with − and + for millisecond delays.
private struct DelayField: View {
    @Binding var milliseconds: Int
    let step: Int
    let label: LocalizedStringKey

    var body: some View {
        HStack(spacing: 0) {
            Button { milliseconds -= step } label: {
                Image(systemName: "minus").frame(width: 40, height: 36).contentShape(.rect)
            }
            .accessibilityLabel(Text("Decrease \(Text(label))"))
            Text("\(milliseconds) ms")
                .monospacedDigit()
                .foregroundStyle(milliseconds == 0 ? Theme.textSecondary : Theme.accentText)
                .frame(maxWidth: .infinity)
                .onTapGesture(count: 2) { milliseconds = 0 }
                .help("Double-click to reset")
            Button { milliseconds += step } label: {
                Image(systemName: "plus").frame(width: 40, height: 36).contentShape(.rect)
            }
            .accessibilityLabel(Text("Increase \(Text(label))"))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .foregroundStyle(Theme.textSecondary)
        .background(Theme.well, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.panel))
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(milliseconds) milliseconds")
    }
}

// MARK: - Equalizer

/// The Figma's collapsible equalizer: "Open/Close Equalizer" bar, tall faders, dB chips.
private struct EqualizerPanel: View {
    @Binding var isOpen: Bool
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 10) {
                    Text(isOpen ? "Close Equalizer" : "Open Equalizer")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isOpen {
                HStack(alignment: .top, spacing: 8) {
                    band(L("Preamp"), value: $settings.equalizerPreamp)
                    ForEach(0..<Equalizer.bandCount, id: \.self) { index in
                        band(
                            Equalizer.label(for: Equalizer.frequencies.indices.contains(index) ? Equalizer.frequencies[index] : 0),
                            value: Binding(get: { settings.equalizerBands[index] }, set: { settings.setBand(index, to: $0) })
                        )
                    }
                }
                .padding(.top, 18)
                .padding(.bottom, 20)
            }
        }
        .background(isOpen ? Theme.panel : Theme.well, in: .rect(cornerRadius: 2))
    }

    private func band(_ label: String, value: Binding<Float>) -> some View {
        VStack(spacing: 0) {
            Fader(value: value, label: label)
                .frame(width: 24, height: 240)
            Text(label)
                .font(.inter(13))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .fixedSize()
                .padding(.top, 26)
            Text("\(value.wrappedValue, specifier: "%.1f") dB")
                .font(.inter(12).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 60, height: 32)
                .background(Theme.well, in: .rect(cornerRadius: 6))
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Vertical EQ fader: dark well filled dark-orange from the bottom, orange 24×8 thumb.
private struct Fader: View {
    @Binding var value: Float
    let label: String
    private let range: ClosedRange<Float> = -20...20

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let fraction = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let y = (height - 8) * (1 - fraction) + 4
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6).fill(Theme.well).frame(width: 16)
                RoundedRectangle(cornerRadius: 4).fill(Theme.accentWell)
                    .frame(width: 12, height: max(height - y - 2, 0))
                    .offset(y: y)
                RoundedRectangle(cornerRadius: 4).fill(Theme.accentDim)
                    .frame(width: 24, height: 8)
                    .offset(y: y - 4)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let f = Float(1 - min(max((drag.location.y - 4) / (height - 8), 0), 1))
                // Snap to 0.5 dB steps.
                value = ((range.lowerBound + f * (range.upperBound - range.lowerBound)) * 2).rounded() / 2
            })
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(value.formatted()) decibels")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(value + 1, range.upperBound)
            case .decrement: value = max(value - 1, range.lowerBound)
            @unknown default: break
            }
        }
    }
}
