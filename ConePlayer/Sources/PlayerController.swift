import AppKit
import Observation
import VLCKit

/// Owns the VLCKit media player and publishes its state to SwiftUI.
@MainActor
@Observable
final class PlayerController {
    struct Track: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let isSelected: Bool
    }

    private(set) var current: MediaItem?
    private(set) var queue: [MediaItem] = [] {
        didSet { if queue != oldValue { resetPlayOrder() } }
    }
    /// The order `queue` plays in: shuffled or not. `next` and `previous` walk it.
    private(set) var playOrder = PlayOrder()
    private(set) var isPlaying = false
    private(set) var elapsed: Duration = .zero
    private(set) var duration: Duration = .zero
    private(set) var errorMessage: String?
    /// Set while the "You've watched till …" banner offers to resume.
    private(set) var resumeOffer: Duration?
    private(set) var isRecording = false
    /// The last finished recording, shown in a "Saved recording" banner.
    private(set) var savedRecording: URL?

    /// "Artist - Title" from the file's metadata, falling back to the file name.
    private(set) var displayTitle = ""
    private(set) var artwork: NSImage?

    /// 0...1 playback position. While scrubbing, setting it seeks.
    var position: Double = 0 {
        didSet {
            guard isScrubbing else { return }
            let position = position
            vlc.run { $0.position = position }
        }
    }
    var isScrubbing = false

    /// The Mac's output volume, 0…100%. It follows the keyboard's volume keys and
    /// Control Center; setting it changes the Mac's volume. VLC's own gain stays at 100%.
    var volume: Double {
        get { systemVolume.isMuted ? 0 : systemVolume.level * 100 }
        set { systemVolume.setLevel(min(max(newValue, 0), 100) / 100) }
    }
    var isMuted: Bool { systemVolume.isMuted || systemVolume.level == 0 }
    /// False when the current output's volume can't be changed (HDMI, some USB DACs).
    var canChangeVolume: Bool { systemVolume.canSetVolume }
    let systemVolume = SystemVolume()
    /// Media keys and Control Center's Now Playing.
    @ObservationIgnored private lazy var nowPlaying = NowPlaying(player: self)

    /// The view VLC renders video into. There is one for the app's lifetime.
    let videoView: NSView = {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        return view
    }()

    /// The VLC player, reached only through its queue: see `VLCQueue`.
    private let vlc: VLCQueue

    /// The VLC instance playback runs on, for attaching the login dialog provider.
    private(set) var vlcLibrary: VLCLibrary
    private var pollTask: Task<Void, Never>?
    /// The player's state as of the last poll.
    private var state: VLCMediaPlayerState = .stopped
    private(set) var audioTracks: [Track] = []
    private(set) var subtitleTracks: [Track] = []
    /// Raised whenever the media changes, so a poll that started before can be ignored.
    private var generation = 0
    private var hasStarted = false
    /// Set by VLC's own "playing" event. A file of a second or so can start and finish
    /// between two polls, which then never see it playing.
    private var didPlay = false
    /// Set when the last item finishes, so the bar shows 00:00:00 instead of VLC's final position.
    private var isAtEnd = false
    private var loadedArtworkURL: URL?
    /// Elapsed time when progress was last saved, to save every few seconds.
    private var lastSaved: Duration = .zero
    private var terminationObserver: (any NSObjectProtocol)?
    /// The file whose sandbox access we hold; see `beginAccess(to:)`.
    private var accessedURL: URL?
    /// Subtitle files being read for the current item (access held until it changes).
    @ObservationIgnored private var accessedSubtitles: [URL] = []
    /// Subtitle files attached to an item with Add Subtitles; set by the app.
    @ObservationIgnored var attachedSubtitles: (MediaItem) -> [URL] = { _ in [] }
    /// Audio files added to an item with Add Audio Track…; set by the app.
    @ObservationIgnored var attachedAudio: (MediaItem) -> [URL] = { _ in [] }
    @ObservationIgnored private lazy var delegateBridge = PlayerDelegateBridge(controller: self)

    let settings: SettingsStore
    let history: PlaybackHistory

    init(settings: SettingsStore, history: PlaybackHistory) {
        self.settings = settings
        self.history = history
        instanceEffects = settings.videoEffects
        let player = Self.makePlayer(effects: instanceEffects)
        vlcLibrary = player.libraryInstance
        vlc = VLCQueue(player: player)
        // Before anything plays, so no VLC thread is running yet.
        player.drawable = videoView
        player.delegate = delegateBridge
        settings.onChange = { [weak self] in self?.applySettings() }
        _ = nowPlaying
        startPolling()
        // Save the exact position on quit, not just the last 5-second checkpoint.
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveProgress() }
        }
    }

    // MARK: - Commands

    /// Plays `item`; `queue` is the list that previous/next walk through.
    /// `startingAt` starts at that point instead of where it was left, paused if `paused`.
    func play(_ item: MediaItem, in queue: [MediaItem]? = nil, startingAt startPoint: Duration? = nil, paused: Bool = false) {
        saveProgress()
        beginAccess(to: item.url)
        // A file from Recent or a playlist that was saved without a bookmark, or that
        // moved, can't be read; say so instead of showing a silent black screen.
        guard item.isStream || FileManager.default.isReadableFile(atPath: item.url.path) else {
            generation += 1
            vlc.run { $0.stop() }
            // Current first: a new queue's shuffled order starts with it.
            current = item
            if let queue { self.queue = queue }
            displayTitle = item.title
            artwork = nil
            isPlaying = false
            position = 0
            elapsed = .zero
            duration = .zero
            resumeOffer = nil
            errorMessage = L("Cone Player can't read “\(item.fileName)”. Open it again with File › Open to give it access.")
            return
        }
        if item.isStream && settings.keepsStreamsInRecent && settings.savesHistory { history.touch(item) }
        // Current first: a new queue's shuffled order starts with it.
        current = item
        if let queue { self.queue = queue } else if !self.queue.contains(item) { self.queue = [item] }
        errorMessage = nil
        displayTitle = item.title
        artwork = nil
        loadedArtworkURL = nil
        position = 0
        duration = .zero
        hasStarted = false
        didPlay = false
        isAtEnd = false
        lastSaved = .zero
        resumeOffer = nil
        isPlaying = false
        state = .opening
        audioTracks = []
        subtitleTracks = []
        generation += 1
        // (option, trusted): VLCMedia is made on VLC's queue, from these.
        var options: [(String, Bool)] = []
        if let startPoint {
            let seconds = Double(startPoint.components.seconds) + Double(startPoint.components.attoseconds) / 1e18
            options.append((":start-time=\(String(format: "%.2f", seconds))", false))
            if paused { options.append((":start-paused", true)) }
        } else if settings.savesHistory, let resumePoint = history.resumePoint(for: item) {
            switch settings.resumeMode {
            case .always:
                options.append((":start-time=\(resumePoint.components.seconds)", false))
            case .ask:
                resumeOffer = resumePoint
            case .never:
                break
            }
        }
        if item.isStream {
            options.append((":network-caching=\(Int(settings.networkCaching))", false))
        }
        if !settings.hardwareDecoding {
            // Pick FFmpeg's decoder instead of VideoToolbox, without its hardware path.
            // Neither option is on VLC's list of options a file may set, so they have
            // to be added as trusted or they're silently ignored.
            options.append((":codec=avcodec,any", true))
            options.append((":no-hw-dec", true))
        }
        if !settings.preferredAudioLanguage.isEmpty {
            options.append((":audio-language=\(settings.preferredAudioLanguage)", false))
        }
        if !settings.preferredSubtitleLanguage.isEmpty {
            options.append((":sub-language=\(settings.preferredSubtitleLanguage)", false))
        }
        let subtitleFiles = item.kind == .video ? attachedSubtitles(item) : []
        let audioFiles = item.kind == .video ? attachedAudio(item) : []
        let readable = Set(beginSubtitleAccess(subtitleFiles + audioFiles))
        let subtitles = subtitleFiles.filter(readable.contains)
        let audio = audioFiles.filter(readable.contains)
        let url = item.url, fileName = item.fileName, sendableOptions = options
        vlc.run { [weak self] player in
            guard let media = VLCMedia(url: url) else {
                Task { @MainActor in self?.errorMessage = L("Cone Player can't open \(fileName).") }
                return
            }
            for (option, trusted) in sendableOptions {
                if trusted { media.addOption(option, withFlags: .trusted) } else { media.addOption(option) }
            }
            player.media = media
            for subtitle in subtitles {
                player.addPlaybackSlave(subtitle, type: .subtitle, enforce: false)
            }
            for track in audio {
                player.addPlaybackSlave(track, type: .audio, enforce: false)
            }
            player.audio?.volume = 100
            player.play()
        }
    }

    /// Adds subtitle files to what's playing now; the first one is shown.
    func addSubtitles(_ urls: [URL]) {
        guard current != nil, !urls.isEmpty else { return }
        let urls = urls.filter { url in !accessedSubtitles.contains(url) }
        accessedSubtitles += urls.map { url in
            _ = url.startAccessingSecurityScopedResource()
            return url
        }
        vlc.run { player in
            for (index, url) in urls.enumerated() {
                player.addPlaybackSlave(url, type: .subtitle, enforce: index == 0)
            }
        }
    }

    /// Adds audio files to what's playing now and switches to the first one.
    func addAudioTracks(_ urls: [URL]) {
        guard current != nil, !urls.isEmpty else { return }
        let urls = urls.filter { url in !accessedSubtitles.contains(url) }
        accessedSubtitles += urls.map { url in
            _ = url.startAccessingSecurityScopedResource()
            return url
        }
        vlc.run { player in
            for (index, url) in urls.enumerated() {
                player.addPlaybackSlave(url, type: .audio, enforce: index == 0)
            }
        }
    }

    /// Holds sandbox access to an item's subtitle and audio files, giving up the previous item's
    /// once VLC's queue is past it.
    private func beginSubtitleAccess(_ urls: [URL]) -> [URL] {
        let previous = accessedSubtitles
        if !previous.isEmpty {
            vlc.run { _ in previous.forEach { $0.stopAccessingSecurityScopedResource() } }
        }
        accessedSubtitles = urls
        urls.forEach { _ = $0.startAccessingSecurityScopedResource() }
        return urls.filter { FileManager.default.isReadableFile(atPath: $0.path) }
    }

    /// Plays if paused or stopped (for the Play media key; Play/Pause toggles).
    func resume() {
        if !isPlaying { togglePlayPause() }
    }

    func pause() {
        vlc.run { if $0.isPlaying { $0.pause() } }
    }

    /// Jumps to an absolute time, e.g. from Control Center's scrubber.
    func seek(toSeconds seconds: Double) {
        guard current != nil else { return }
        let milliseconds = Int32(clamping: Int(max(seconds, 0) * 1000))
        vlc.run { $0.time = VLCTime(int: milliseconds) }
    }

    func togglePlayPause() {
        guard current != nil else { return }
        // Decided on VLC's queue, from the player's state at that moment.
        vlc.run { [weak self] player in
            if player.isPlaying {
                player.pause()
            } else if player.state != .paused {
                // Finished or stopped: start the item again.
                Task { @MainActor in
                    if let self, let current = self.current { self.play(current) }
                }
            } else {
                player.play()
            }
        }
    }

    func jumpForward() { skip(by: settings.jumpInterval) }
    func jumpBack() { skip(by: -settings.jumpInterval) }

    func skip(by seconds: Int) {
        guard current != nil else { return }
        vlc.run { player in
            let target = max(0, Int(player.time.intValue) + seconds * 1000)
            player.time = VLCTime(int: Int32(clamping: target))
        }
    }

    /// Adds files to the end of the queue, skipping ones already in it. With nothing
    /// playing, plays them.
    func addToQueue(_ items: [MediaItem]) {
        guard current != nil else {
            if let first = items.first { play(first, in: items) }
            return
        }
        let added = items.filter { !queue.contains($0) }
        guard !added.isEmpty else { return }
        isAddingToQueue = true
        defer { isAddingToQueue = false }
        queue += added
        var generator = SystemRandomNumberGenerator()
        playOrder.add(added, after: current, shuffled: settings.isShuffled, using: &generator)
    }

    // MARK: - Repeat and shuffle

    var repeatMode: RepeatMode { settings.repeatMode }
    var isShuffled: Bool { settings.isShuffled }

    func setRepeatMode(_ mode: RepeatMode) {
        settings.repeatMode = mode
        nowPlaying.update()
    }

    /// Off → All → One, as the control bar's button does.
    func cycleRepeatMode() { setRepeatMode(repeatMode.following) }

    /// Turning shuffle on keeps the current item playing and shuffles the rest after it.
    func setShuffled(_ shuffled: Bool) {
        guard shuffled != settings.isShuffled else { return }
        settings.isShuffled = shuffled
        resetPlayOrder()
        nowPlaying.update()
    }

    func toggleShuffle() { setShuffled(!isShuffled) }

    /// Set while `addToQueue` places new items itself, so they keep the order's place.
    @ObservationIgnored private var isAddingToQueue = false

    /// Whether `playOrder` was last made shuffled, to notice a profile switch changing it.
    @ObservationIgnored private var orderIsShuffled = false

    private func resetPlayOrder() {
        guard !isAddingToQueue else { return }
        orderIsShuffled = settings.isShuffled
        var generator = SystemRandomNumberGenerator()
        playOrder.reset(queue: queue, current: current, shuffled: settings.isShuffled, using: &generator)
    }

    // MARK: - Next and previous

    private var nextItem: MediaItem? {
        current.flatMap { playOrder.item(after: $0, wraps: repeatMode == .all) }
    }

    var hasNext: Bool { nextItem != nil }
    var hasPrevious: Bool {
        current.flatMap { playOrder.item(before: $0, wraps: repeatMode == .all) } != nil
    }

    /// Plays the next item in the play order. With Repeat All it goes round again, in a
    /// new random order when shuffled. Repeat One doesn't stop it moving on.
    func next() {
        guard let current, let next = nextItem else { return }
        if isShuffled, repeatMode == .all, current == playOrder.items.last, playOrder.items.count > 1 {
            var generator = SystemRandomNumberGenerator()
            playOrder.reshuffle(avoidingFirst: current, using: &generator)
            if let first = playOrder.items.first { play(first) }
            return
        }
        play(next)
    }

    /// Restarts the current item if it has played a few seconds, otherwise goes back one.
    func previous() {
        if elapsed > .seconds(3) || !hasPrevious {
            vlc.run { $0.position = 0 }
        } else if let current, let previous = playOrder.item(before: current, wraps: repeatMode == .all) {
            play(previous)
        }
    }

    /// Jumps to where the file was left off, from the resume banner.
    func acceptResume() {
        guard let offer = resumeOffer else { return }
        let milliseconds = Int32(clamping: Int(offer.components.seconds) * 1000)
        vlc.run { $0.time = VLCTime(int: milliseconds) }
        resumeOffer = nil
    }

    func dismissResume() {
        resumeOffer = nil
    }

    // MARK: - Volume

    func volumeUp() {
        if systemVolume.isMuted { systemVolume.setMuted(false) }
        volume = min(volume + Double(settings.volumeStep), 100)
    }

    func volumeDown() {
        volume = max(volume - Double(settings.volumeStep), 0)
    }

    func toggleMute() {
        systemVolume.setMuted(!systemVolume.isMuted)
    }

    // MARK: - Recording

    /// Movies › Cone Player Recordings, the real folder rather than the sandbox container's.
    static var recordingsFolder: URL {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first?.resolvingSymlinksInPath()
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return movies.appending(path: "Cone Player Recordings", directoryHint: .isDirectory)
    }

    func toggleRecording() {
        guard current != nil else { return }
        if isRecording {
            vlc.run { $0.stopRecording() }
        } else {
            let folder = Self.recordingsFolder
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                errorMessage = L("Couldn't create the recordings folder: \(error.localizedDescription)")
                return
            }
            savedRecording = nil
            let path = folder.path
            vlc.run { $0.startRecording(atPath: path) }
        }
    }

    func dismissSavedRecording() {
        savedRecording = nil
    }

    fileprivate func vlcStartedPlaying() {
        if current != nil { didPlay = true }
    }

    fileprivate func recordingStarted() {
        isRecording = true
    }

    fileprivate func recordingStopped(at url: URL?) {
        isRecording = false
        savedRecording = url
    }

    func stop() {
        defer { nowPlaying.clear() }
        let wasRecording = isRecording
        saveProgress()
        generation += 1
        vlc.run { player in
            if wasRecording { player.stopRecording() }
            player.stop()
        }
        // VLC's queue may still be reading the file: give up access after it's done.
        let accessed = accessedURL
        accessedURL = nil
        if let accessed { vlc.run { _ in accessed.stopAccessingSecurityScopedResource() } }
        current = nil
        queue = []
    }

    // MARK: - Settings

    /// The video effects the current VLC instance was made with.
    @ObservationIgnored private var instanceEffects = VideoEffects()
    @ObservationIgnored private var effectsRestart: Task<Void, Never>?
    /// Called with each new VLC instance, so its dialogs (logins, errors) are shown.
    @ObservationIgnored var onNewLibrary: (VLCLibrary) -> Void = { _ in }

    private static func makePlayer(effects: VideoEffects) -> VLCMediaPlayer {
        // VLC's OpenGL output asserts on recent macOS; the AVSampleBufferDisplayLayer
        // output is what VLC 4 itself uses on Apple platforms.
        VLCMediaPlayer(options: ["--vout=samplebufferdisplay"] + effects.libraryOptions)
    }

    /// VLC only reads video filters when it starts: when they change, a new VLC
    /// instance takes over, and what was playing continues where it was.
    private func restartIfEffectsChanged() {
        guard settings.videoEffects != instanceEffects else { return }
        effectsRestart?.cancel()
        effectsRestart = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self, self.settings.videoEffects != self.instanceEffects else { return }
            self.restartVLC()
        }
    }

    private func restartVLC() {
        let effects = settings.videoEffects
        instanceEffects = effects
        let item = current, queue = self.queue, wasPlaying = isPlaying, position = elapsed
        saveProgress()
        let player = Self.makePlayer(effects: effects)
        vlcLibrary = player.libraryInstance
        onNewLibrary(vlcLibrary)
        // Before it plays, so no VLC thread is running yet.
        player.drawable = videoView
        player.delegate = delegateBridge
        vlc.replace(with: player)
        applySettings()
        guard let item else { return }
        // Back to where it was, rather than where it was last saved.
        play(item, in: queue, startingAt: position, paused: !wasPlaying)
    }

    /// Pushes the current settings into VLC. Delays and subtitle size only stick
    /// once a file is playing, so this also runs when playback starts.
    private func applySettings() {
        restartIfEffectsChanged()
        // Switching profile can turn shuffle on or off.
        if settings.isShuffled != orderIsShuffled { resetPlayOrder() }
        let rate = Float(settings.playbackRate)
        let audioDelay = settings.audioDelay * 1000
        let subtitleDelay = settings.subtitleDelay * 1000
        let subtitleScale = Float(settings.subtitleScale)
        let equalizer = settings.isEqualizerEnabled ? (settings.equalizerPreamp, settings.equalizerBands) : nil
        let deinterlace: VLCDeinterlace = switch settings.deinterlace {
        case .automatic: .auto
        case .on: .on
        case .off: .off
        }
        let aspectRatio = settings.aspectRatio.isEmpty ? nil : settings.aspectRatio
        let fit: VLCMediaPlayer.VideoFitMode = switch settings.videoFit {
        case .fit: .smaller
        case .fill: .larger
        case .width: .width
        case .height: .height
        }
        let colorAdjust = settings.isColorAdjustEnabled
            ? [settings.brightness, settings.contrast, settings.saturation, settings.hue, settings.gamma]
            : nil

        vlc.run { player in
            player.rate = rate
            player.currentAudioPlaybackDelay = audioDelay
            player.currentVideoSubTitleDelay = subtitleDelay
            player.currentSubTitleFontScale = subtitleScale
            player.equalizer = equalizer.map { Equalizer.make(preamp: $0.0, bands: $0.1) }
            player.setDeinterlace(deinterlace, withFilter: "yadif")
            player.videoAspectRatio = aspectRatio
            player.videoFitMode = fit
            let adjust = player.adjustFilter
            adjust.isEnabled = colorAdjust != nil
            if let values = colorAdjust {
                adjust.brightness.value = NSNumber(value: values[0])
                adjust.contrast.value = NSNumber(value: values[1])
                adjust.saturation.value = NSNumber(value: values[2])
                adjust.hue.value = NSNumber(value: values[3])
                adjust.gamma.value = NSNumber(value: values[4])
            }
        }
    }

    // MARK: - Tracks

    func selectAudioTrack(_ id: String) {
        vlc.run { player in
            player.audioTracks.first { $0.trackId == id }?.isSelectedExclusively = true
        }
    }

    func selectSubtitleTrack(_ id: String?) {
        vlc.run { player in
            guard let id else {
                player.deselectAllTextTracks()
                return
            }
            player.textTracks.first { $0.trackId == id }?.isSelectedExclusively = true
        }
    }

    // MARK: - State sync

    /// VLCKit's delegate callbacks arrive off the main thread; polling a few times a
    /// second keeps the UI in sync. The player is read on VLC's queue, then the
    /// snapshot is applied here, so the main thread never waits for VLC.
    private func startPolling() {
        let vlc = vlc
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                if let generation = self?.generation, self?.current != nil {
                    let snapshot = await vlc.read(PlayerSnapshot.init)
                    // Ignore it if the media changed while it was being read.
                    if self?.generation == generation { self?.refresh(with: snapshot) }
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    /// From VLC's length event. Reading `media.length` while polling takes a lock in
    /// libvlc (VLCKit 4 beta) that can hang the main thread when the media changes.
    func lengthChanged(_ milliseconds: Int64) {
        guard current != nil else { return }
        duration = .milliseconds(Int(milliseconds))
    }

    private func refresh(with snapshot: PlayerSnapshot) {
        guard current != nil else { return }
        let startGeneration = generation
        state = snapshot.state
        if audioTracks != snapshot.audioTracks { audioTracks = snapshot.audioTracks }
        if subtitleTracks != snapshot.subtitleTracks { subtitleTracks = snapshot.subtitleTracks }
        isPlaying = snapshot.isPlaying
        if isPlaying && !hasStarted {
            hasStarted = true
            applySettings()
        }
        if isAtEnd {
            elapsed = .zero
            position = 0
        } else {
            elapsed = .milliseconds(snapshot.milliseconds)
            if !isScrubbing { position = snapshot.position }
        }
        if isPlaying && (elapsed - lastSaved > .seconds(5) || elapsed < lastSaved) {
            saveProgress()
        }
        // Hide the resume banner after a while, as VLC does.
        if resumeOffer != nil && elapsed > .seconds(10) {
            resumeOffer = nil
        }
        if state == .error {
            errorMessage = L("Playback failed.")
        } else if (hasStarted || didPlay) && !isPlaying && state != .paused && state != .opening {
            hasStarted = false
            didPlay = false
            // VLC also stops when a file or stream fails part-way. Only a stop near the
            // end (or the end of a live stream, which has no length) counts as finished.
            let reachedEnd = duration == .zero || snapshot.position >= 0.9 || duration - elapsed < .seconds(3)
            if reachedEnd {
                if let current, duration > .zero, settings.savesHistory { history.markFinished(current) }
                if repeatMode == .one, let current {
                    play(current, startingAt: .zero)
                } else if hasNext && settings.autoPlayNext {
                    next()
                } else {
                    isAtEnd = true
                }
            } else {
                errorMessage = L("Playback stopped unexpectedly. The file may be damaged or the stream unavailable.")
            }
        }
        // If that started the next item, the snapshot's metadata is the previous item's.
        if generation == startGeneration { refreshMetadata(snapshot) }
        nowPlaying.update()
    }

    /// Files picked in the Open panel or dropped on the window are security-scoped:
    /// the sandbox only lets VLC read them while we hold access. Files in the
    /// Movies/Music library don't need this (startAccessing returns false).
    private func beginAccess(to url: URL?) {
        guard url != accessedURL else { return }
        accessedURL?.stopAccessingSecurityScopedResource()
        accessedURL = nil
        if let url, url.startAccessingSecurityScopedResource() {
            accessedURL = url
        }
    }

    private func saveProgress() {
        guard let current, !isAtEnd, elapsed > .zero, duration > .zero else { return }
        if !settings.savesHistory || (current.isStream && !settings.keepsStreamsInRecent) { return }
        lastSaved = elapsed
        history.record(
            current,
            seconds: Double(elapsed.components.seconds),
            progress: elapsed / duration
        )
    }

    private func refreshMetadata(_ snapshot: PlayerSnapshot) {
        guard let current else { return }
        if let title = snapshot.title, !title.isEmpty, title != current.fileName {
            displayTitle = [snapshot.artist, title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " - ")
        }
        if let url = snapshot.artworkURL, url != loadedArtworkURL {
            loadedArtworkURL = url
            artwork = NSImage(contentsOf: url)
        }
    }
}

/// Runs every call to the VLC player on one serial queue, never on the main thread.
///
/// When video starts, VLC's video output attaches to `videoView` by waiting for the main
/// thread (`dispatch_sync`) while it holds locks the player's own calls need. A VLC call
/// made on the main thread at that moment waits for that lock, the video output waits for
/// the main thread, and the app freezes. Here the main thread never waits for VLC.
private final class VLCQueue: @unchecked Sendable {
    // Unchecked: after `init`, `player` is only used on `queue`. libvlc is thread-safe.
    private var player: VLCMediaPlayer
    private let queue = DispatchQueue(label: "com.jeffevertse.ConePlayer.vlc", qos: .userInitiated)

    init(player: VLCMediaPlayer) {
        self.player = player
    }

    /// Hands over to a new player (made with other start options), stopping the old one.
    /// Releasing the old player waits for VLC's threads, which may need the main thread,
    /// so it happens here, never on main.
    func replace(with newPlayer: VLCMediaPlayer) {
        // Unchecked like `player`: from here on it's only used on the queue.
        nonisolated(unsafe) let newPlayer = newPlayer
        queue.async {
            let old = self.player
            old.delegate = nil
            old.stop()
            old.drawable = nil
            self.player = newPlayer
            // Let the old one finish closing on this queue before it's released.
            withExtendedLifetime(old) {}
        }
    }

    /// Runs `work` after the calls queued before it, without waiting.
    func run(_ work: @escaping @Sendable (VLCMediaPlayer) -> Void) {
        queue.async { work(self.player) }
    }

    /// Reads from the player on the queue; the caller awaits without blocking a thread.
    func read<T: Sendable>(_ work: @escaping @Sendable (VLCMediaPlayer) -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work(self.player)) }
        }
    }
}

/// What a poll reads from VLC, copied so it can travel to the main actor.
private struct PlayerSnapshot: Sendable {
    let isPlaying: Bool
    let state: VLCMediaPlayerState
    let milliseconds: Int
    let position: Double
    let title: String?
    let artist: String?
    let artworkURL: URL?
    let audioTracks: [PlayerController.Track]
    let subtitleTracks: [PlayerController.Track]

    init(_ player: VLCMediaPlayer) {
        isPlaying = player.isPlaying
        state = player.state
        milliseconds = Int(player.time.intValue)
        position = Double(player.position)
        let meta = player.media?.metaData
        title = meta?.title
        artist = meta?.artist
        artworkURL = meta?.artworkURL
        audioTracks = player.audioTracks.map(PlayerController.Track.init)
        subtitleTracks = player.textTracks.map(PlayerController.Track.init)
    }
}

private extension PlayerController.Track {
    init(_ track: VLCMediaPlayer.Track) {
        self.init(id: track.trackId, name: track.trackName, isSelected: track.isSelected)
    }
}

/// Receives VLCKit's length, playing and recording callbacks (on VLC's threads) and forwards them
/// to the main actor. Everything else is read by polling.
private final class PlayerDelegateBridge: NSObject, VLCMediaPlayerDelegate, @unchecked Sendable {
    private weak var controller: PlayerController?

    @MainActor init(controller: PlayerController) {
        self.controller = controller
    }

    @objc(mediaPlayerLengthChanged:)
    func mediaPlayerLengthChanged(_ length: Int64) {
        Task { @MainActor [weak controller] in controller?.lengthChanged(length) }
    }

    @objc(mediaPlayerStateChanged:)
    func mediaPlayerStateChanged(_ newState: VLCMediaPlayerState) {
        guard newState == .playing else { return }
        Task { @MainActor [weak controller] in controller?.vlcStartedPlaying() }
    }

    @objc(mediaPlayerStartedRecording:)
    func mediaPlayerStartedRecording(_ player: VLCMediaPlayer) {
        Task { @MainActor [weak controller] in controller?.recordingStarted() }
    }

    @objc(mediaPlayer:recordingStoppedAtURL:)
    func mediaPlayer(_ player: VLCMediaPlayer, recordingStoppedAt url: URL?) {
        Task { @MainActor [weak controller] in controller?.recordingStopped(at: url) }
    }
}
