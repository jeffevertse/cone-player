import AppKit
import Observation
import VLCKit

/// User preferences, saved in UserDefaults and applied to the player as they change.
@MainActor
@Observable
final class SettingsStore {
    enum ResumeMode: String, CaseIterable {
        case ask = "Ask"
        case always = "Always"
        case never = "Never"

        /// Shown in Settings, in the chosen language.
        @MainActor var title: String {
            switch self {
            case .ask: L("Ask")
            case .always: L("Always")
            case .never: L("Never")
            }
        }
    }

    enum Deinterlace: String, CaseIterable {
        case automatic = "Automatic"
        case on = "On"
        case off = "Off"

        /// Shown in Settings, in the chosen language.
        @MainActor var title: String {
            switch self {
            case .automatic: L("Automatic")
            case .on: L("On")
            case .off: L("Off")
            }
        }
    }

    enum VideoFit: String, CaseIterable {
        case fit = "Fit inside window"
        case fill = "Fill window"
        case width = "Fit width"
        case height = "Fit height"

        /// Shown in Settings, in the chosen language.
        @MainActor var title: String {
            switch self {
            case .fit: L("Fit inside window")
            case .fill: L("Fill window")
            case .width: L("Fit width")
            case .height: L("Fit height")
            }
        }
    }

    enum Appearance: String, CaseIterable {
        case system = "System"
        case dark = "Dark"
        case light = "Light"

        /// Shown in Settings, in the chosen language.
        @MainActor var title: String {
            switch self {
            case .system: L("System")
            case .dark: L("Dark")
            case .light: L("Light")
            }
        }
    }

    enum ControlsAutoHide: String, CaseIterable {
        case always = "Always"
        case fullScreenOnly = "In Full Screen Only"
        case never = "Never"

        /// Shown in Settings, in the chosen language.
        @MainActor var title: String {
            switch self {
            case .always: L("Always")
            case .fullScreenOnly: L("In Full Screen Only")
            case .never: L("Never")
            }
        }
    }

    enum LibraryLayout: String, CaseIterable {
        case grid = "Grid"
        case list = "List"

        /// Shown in Settings, in the chosen language.
        @MainActor var title: String {
            switch self {
            case .grid: L("Grid")
            case .list: L("List")
            }
        }
    }

    static let aspectRatios = ["", "16:9", "4:3", "16:10", "1:1", "5:4", "2.21:1", "2.35:1", "2.39:1"]

    // MARK: Playback

    /// What to do when opening a file that was stopped part-way.
    var resumeMode: ResumeMode = .ask { didSet { changed("resumeMode", resumeMode.rawValue) } }

    /// Playback speed, 0.25×–4×.
    var playbackRate: Double = 1 { didSet { changed("playbackRate", playbackRate) } }
    /// Seconds the ±jump buttons and ⌘← / ⌘→ move.
    var jumpInterval: Int = 10 { didSet { changed("jumpInterval", jumpInterval) } }
    /// Play the next item in the list when one finishes.
    var autoPlayNext = true { didSet { changed("autoPlayNext", autoPlayNext) } }
    /// Change these through the player, which keeps its play order in step.
    var repeatMode: RepeatMode = .off { didSet { changed("repeatMode", repeatMode.rawValue) } }
    var isShuffled = false { didSet { changed("isShuffled", isShuffled) } }

    // MARK: Audio

    /// Milliseconds; positive delays the audio.
    var audioDelay: Int = 0 { didSet { changed("audioDelay", audioDelay) } }
    /// ISO 639 code such as "en", or empty for the file's default.
    var preferredAudioLanguage = "" { didSet { changed("preferredAudioLanguage", preferredAudioLanguage) } }
    var isEqualizerEnabled = false { didSet { changed("isEqualizerEnabled", isEqualizerEnabled) } }
    /// Index into `Equalizer.presetNames`, or nil once the bands are edited by hand.
    var equalizerPreset: Int? { didSet { changed("equalizerPreset", equalizerPreset ?? -1) } }
    /// -20…20 dB.
    var equalizerPreamp: Float = 12 { didSet { changed("equalizerPreamp", equalizerPreamp) } }
    /// Ten bands, -20…20 dB each.
    var equalizerBands: [Float] = Array(repeating: 0, count: Equalizer.bandCount) {
        didSet { changed("equalizerBands", equalizerBands) }
    }

    // MARK: Video

    var deinterlace: Deinterlace = .automatic { didSet { changed("deinterlace", deinterlace.rawValue) } }
    /// "" for the file's own aspect ratio.
    var aspectRatio = "" { didSet { changed("aspectRatio", aspectRatio) } }
    var videoFit: VideoFit = .fit { didSet { changed("videoFit", videoFit.rawValue) } }
    var isColorAdjustEnabled = false { didSet { changed("isColorAdjustEnabled", isColorAdjustEnabled) } }
    /// VLC's adjust filter ranges: brightness and contrast 0…2, saturation 0…3, hue -180…180, gamma 0.01…10.
    var brightness: Double = 1 { didSet { changed("brightness", brightness) } }
    var contrast: Double = 1 { didSet { changed("contrast", contrast) } }
    var saturation: Double = 1 { didSet { changed("saturation", saturation) } }
    var hue: Double = 0 { didSet { changed("hue", hue) } }
    var gamma: Double = 1 { didSet { changed("gamma", gamma) } }

    func resetColorAdjustments() {
        brightness = 1
        contrast = 1
        saturation = 1
        hue = 0
        gamma = 1
    }

    // MARK: Interface

    /// Dark by default, as designed; Light and System are options.
    var appearance: Appearance = .dark {
        didSet {
            changed("appearance", appearance.rawValue)
            applyAppearance()
        }
    }

    /// Sets the whole app's appearance, including Settings and sheets.
    func applyAppearance() {
        switch appearance {
        case .system: NSApp?.appearance = nil
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        }
    }

    /// The welcome window has been shown (or this Mac used Cone Player before it existed).
    var hasSeenOnboarding = false { didSet { changed("hasSeenOnboarding", hasSeenOnboarding) } }

    /// Preferences an earlier version would have saved: their owner needs no welcome.
    static func hasEarlierUse(_ defaults: UserDefaults) -> Bool {
        ["playbackHistory", "playlists", "libraryFolders", "appearance", "startScreen", "libraryLayout"]
            .contains { defaults.object(forKey: $0) != nil }
    }

    var accentColor: AccentColor = .orange {
        didSet {
            changed("accentColor", accentColor.rawValue)
            CurrentAccent.shared.color = accentColor
        }
    }

    var startScreen: LibrarySection = .home { didSet { changed("startScreen", startScreen.rawValue) } }
    var libraryLayout: LibraryLayout = .grid { didSet { changed("libraryLayout", libraryLayout.rawValue) } }
    var showsMiniplayer = true { didSet { changed("showsMiniplayer", showsMiniplayer) } }
    /// When the controls hide while a video plays and the pointer rests.
    var controlsAutoHide: ControlsAutoHide = .always { didSet { changed("controlsAutoHide", controlsAutoHide.rawValue) } }
    /// Seconds the pointer rests before the controls hide.
    var controlsHideDelay = 3 { didSet { changed("controlsHideDelay", controlsHideDelay) } }

    // MARK: Controls

    /// Negate colors (Settings › Video › Effects).
    var videoEffects = VideoEffects() {
        didSet { if videoEffects != oldValue { changed("videoEffects", (try? JSONEncoder().encode(videoEffects)) ?? Data()) } }
    }

    /// What the player's control bar shows, from Customize Control Bar.
    var controlBarLayout = ControlBarLayout() {
        didSet { if controlBarLayout != oldValue { changed("controlBarLayout", (try? JSONEncoder().encode(controlBarLayout)) ?? Data()) } }
    }

    /// Keyboard shortcuts, as changed in Settings › Controls.
    var shortcuts = ShortcutMap() {
        didSet { changed("shortcuts", (try? JSONEncoder().encode(shortcuts)) ?? Data()) }
    }

    // MARK: Privacy

    /// Remember positions and recently played items. Off means no Recent, no resume.
    var savesHistory = true { didSet { changed("savesHistory", savesHistory) } }

    // MARK: Performance

    /// Decode video with VideoToolbox (the GPU). Off forces software decoding, which
    /// can help with files the hardware decoder shows glitches on.
    var hardwareDecoding = true { didSet { changed("hardwareDecoding", hardwareDecoding) } }

    // MARK: Network

    /// Milliseconds VLC buffers network streams before playing.
    var networkCaching: Double = 1000 { didSet { changed("networkCaching", networkCaching) } }
    var keepsStreamsInRecent = true { didSet { changed("keepsStreamsInRecent", keepsStreamsInRecent) } }

    // MARK: Volume

    /// Percent of the Mac's volume per ⌘↑ / ⌘↓ or scroll step, 1…25.
    var volumeStep: Int = 5 { didSet { changed("volumeStep", volumeStep) } }

    // MARK: Subtitles

    /// Milliseconds; positive shows subtitles later.
    var subtitleDelay: Int = 0 { didSet { changed("subtitleDelay", subtitleDelay) } }
    /// 0.5×–2× of VLC's default subtitle size.
    var subtitleScale: Double = 1 { didSet { changed("subtitleScale", subtitleScale) } }
    var preferredSubtitleLanguage = "" { didSet { changed("preferredSubtitleLanguage", preferredSubtitleLanguage) } }

    /// Called after any setting changes; the player re-applies them.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isLoading = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
        loadProfiles()
    }

    /// Reads every setting, using the default for any that isn't saved.
    private func load() {
        isLoading = true
        defer { isLoading = false }
        resumeMode = defaults.string(forKey: "resumeMode").flatMap(ResumeMode.init(rawValue:)) ?? .ask
        playbackRate = defaults.object(forKey: "playbackRate") as? Double ?? 1
        jumpInterval = defaults.object(forKey: "jumpInterval") as? Int ?? 10
        autoPlayNext = defaults.object(forKey: "autoPlayNext") as? Bool ?? true
        repeatMode = defaults.string(forKey: "repeatMode").flatMap(RepeatMode.init(rawValue:)) ?? .off
        isShuffled = defaults.bool(forKey: "isShuffled")
        audioDelay = defaults.object(forKey: "audioDelay") as? Int ?? 0
        preferredAudioLanguage = defaults.string(forKey: "preferredAudioLanguage") ?? ""
        isEqualizerEnabled = defaults.bool(forKey: "isEqualizerEnabled")
        let preset = defaults.object(forKey: "equalizerPreset") as? Int ?? -1
        equalizerPreset = preset >= 0 ? preset : nil
        equalizerPreamp = defaults.object(forKey: "equalizerPreamp") as? Float ?? 12
        if let bands = defaults.array(forKey: "equalizerBands") as? [Float], bands.count == Equalizer.bandCount {
            equalizerBands = bands
        } else {
            equalizerBands = Array(repeating: 0, count: Equalizer.bandCount)
        }
        deinterlace = defaults.string(forKey: "deinterlace").flatMap(Deinterlace.init(rawValue:)) ?? .automatic
        aspectRatio = defaults.string(forKey: "aspectRatio") ?? ""
        videoFit = defaults.string(forKey: "videoFit").flatMap(VideoFit.init(rawValue:)) ?? .fit
        isColorAdjustEnabled = defaults.bool(forKey: "isColorAdjustEnabled")
        brightness = defaults.object(forKey: "brightness") as? Double ?? 1
        contrast = defaults.object(forKey: "contrast") as? Double ?? 1
        saturation = defaults.object(forKey: "saturation") as? Double ?? 1
        hue = defaults.object(forKey: "hue") as? Double ?? 0
        gamma = defaults.object(forKey: "gamma") as? Double ?? 1
        appearance = defaults.string(forKey: "appearance").flatMap(Appearance.init(rawValue:)) ?? .dark
        hasSeenOnboarding = defaults.object(forKey: "hasSeenOnboarding") as? Bool ?? Self.hasEarlierUse(defaults)
        accentColor = defaults.string(forKey: "accentColor").flatMap(AccentColor.init(rawValue:)) ?? .orange
        startScreen = defaults.string(forKey: "startScreen").flatMap(LibrarySection.init(rawValue:)) ?? .home
        libraryLayout = defaults.string(forKey: "libraryLayout").flatMap(LibraryLayout.init(rawValue:)) ?? .grid
        showsMiniplayer = defaults.object(forKey: "showsMiniplayer") as? Bool ?? true
        controlsAutoHide = defaults.string(forKey: "controlsAutoHide").flatMap(ControlsAutoHide.init(rawValue:)) ?? .always
        controlsHideDelay = defaults.object(forKey: "controlsHideDelay") as? Int ?? 3
        controlBarLayout = defaults.data(forKey: "controlBarLayout").flatMap { try? JSONDecoder().decode(ControlBarLayout.self, from: $0) } ?? ControlBarLayout()
        videoEffects = defaults.data(forKey: "videoEffects").flatMap { try? JSONDecoder().decode(VideoEffects.self, from: $0) } ?? VideoEffects()
        shortcuts = defaults.data(forKey: "shortcuts").flatMap { try? JSONDecoder().decode(ShortcutMap.self, from: $0) } ?? ShortcutMap()
        networkCaching = defaults.object(forKey: "networkCaching") as? Double ?? 1000
        savesHistory = defaults.object(forKey: "savesHistory") as? Bool ?? true
        hardwareDecoding = defaults.object(forKey: "hardwareDecoding") as? Bool ?? true
        keepsStreamsInRecent = defaults.object(forKey: "keepsStreamsInRecent") as? Bool ?? true
        volumeStep = defaults.object(forKey: "volumeStep") as? Int ?? 5
        subtitleDelay = defaults.object(forKey: "subtitleDelay") as? Int ?? 0
        subtitleScale = defaults.object(forKey: "subtitleScale") as? Double ?? 1
        preferredSubtitleLanguage = defaults.string(forKey: "preferredSubtitleLanguage") ?? ""
    }

    // MARK: - Profiles

    /// A named set of all the settings above (except the welcome window's flag). The
    /// current profile's settings are the ones saved under their own keys; the others are
    /// kept in the `profiles` list until switched to.
    struct Profile: Identifiable, Equatable, Sendable {
        let id: String
        var name: String
    }

    private(set) var profiles: [Profile] = []
    private(set) var activeProfileID = ""

    var activeProfile: Profile {
        profiles.first { $0.id == activeProfileID } ?? Profile(id: activeProfileID, name: L("Default"))
    }

    /// Every key a profile holds: all settings but `hasSeenOnboarding`, which is the Mac's.
    static let profileKeys = [
        "resumeMode", "playbackRate", "jumpInterval", "autoPlayNext", "repeatMode", "isShuffled",
        "audioDelay", "preferredAudioLanguage", "isEqualizerEnabled", "equalizerPreset", "equalizerPreamp",
        "equalizerBands", "deinterlace", "aspectRatio", "videoFit", "isColorAdjustEnabled", "brightness",
        "contrast", "saturation", "hue", "gamma", "appearance", "accentColor", "startScreen", "libraryLayout",
        "showsMiniplayer", "controlsAutoHide", "controlsHideDelay", "videoEffects", "controlBarLayout",
        "shortcuts", "savesHistory", "hardwareDecoding", "networkCaching", "keepsStreamsInRecent",
        "volumeStep", "subtitleDelay", "subtitleScale", "preferredSubtitleLanguage",
    ]

    /// Saved settings of the profiles that aren't current, by profile id.
    @ObservationIgnored private var storedSettings: [String: [String: Any]] = [:]

    private func loadProfiles() {
        let saved = defaults.array(forKey: "profiles") as? [[String: Any]] ?? []
        profiles = saved.compactMap { entry in
            guard let id = entry["id"] as? String, let name = entry["name"] as? String else { return nil }
            storedSettings[id] = entry["settings"] as? [String: Any] ?? [:]
            return Profile(id: id, name: name)
        }
        if let active = defaults.string(forKey: "activeProfile"), profiles.contains(where: { $0.id == active }) {
            activeProfileID = active
        } else if let first = profiles.first {
            // The saved current profile is gone: carry on with the first, as it is.
            activeProfileID = first.id
        } else {
            // First run with profiles: the settings so far become "Default".
            let profile = Profile(id: UUID().uuidString, name: L("Default"))
            profiles = [profile]
            activeProfileID = profile.id
        }
        saveProfiles()
    }

    private func saveProfiles() {
        defaults.set(profiles.map { profile -> [String: Any] in
            var entry: [String: Any] = ["id": profile.id, "name": profile.name]
            if profile.id != activeProfileID { entry["settings"] = storedSettings[profile.id] ?? [:] }
            return entry
        }, forKey: "profiles")
        defaults.set(activeProfileID, forKey: "activeProfile")
    }

    /// The current profile's saved settings.
    private func currentSettings() -> [String: Any] {
        var values: [String: Any] = [:]
        for key in Self.profileKeys {
            if let value = defaults.object(forKey: key) { values[key] = value }
        }
        return values
    }

    /// Switches every setting to the profile's, keeping the current profile's to come back to.
    func switchToProfile(_ id: String) {
        guard id != activeProfileID, profiles.contains(where: { $0.id == id }) else { return }
        storedSettings[activeProfileID] = currentSettings()
        let incoming = storedSettings[id] ?? [:]
        for key in Self.profileKeys {
            if let value = incoming[key] { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        storedSettings[id] = nil
        activeProfileID = id
        saveProfiles()
        load()
        applyAppearance()
        onChange?()
    }

    /// A new profile starting as a copy of the current one's settings, switched to.
    @discardableResult
    func createProfile(named name: String) -> Profile {
        let profile = Profile(id: UUID().uuidString, name: uniqueProfileName(name))
        storedSettings[profile.id] = currentSettings()
        profiles.append(profile)
        saveProfiles()
        switchToProfile(profile.id)
        return profile
    }

    func renameProfile(_ id: String, to name: String) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != profiles[index].name else { return }
        profiles[index].name = uniqueProfileName(trimmed, excluding: id)
        saveProfiles()
    }

    /// Deletes a profile that isn't the current one.
    func deleteProfile(_ id: String) {
        guard id != activeProfileID else { return }
        profiles.removeAll { $0.id == id }
        storedSettings[id] = nil
        saveProfiles()
    }

    /// `name`, or with a number after it if another profile has it ("Movies 2").
    func uniqueProfileName(_ name: String, excluding id: String? = nil) -> String {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let names = Set(profiles.filter { $0.id != id }.map { $0.name.lowercased() })
        let start = base.isEmpty ? "Profile" : base
        guard names.contains(start.lowercased()) else { return start }
        var number = 2
        while names.contains("\(start) \(number)".lowercased()) { number += 1 }
        return "\(start) \(number)"
    }

    /// Loads a VLC equalizer preset into the bands.
    func applyEqualizerPreset(_ index: Int) {
        guard let preset = Equalizer.preset(at: index) else { return }
        equalizerPreamp = preset.preamp
        equalizerBands = preset.bands
        equalizerPreset = index
    }

    /// Sets one band by hand, which leaves any preset.
    func setBand(_ index: Int, to value: Float) {
        equalizerBands[index] = value
        equalizerPreset = nil
    }

    func resetEqualizer() {
        equalizerPreamp = 12
        equalizerBands = Array(repeating: 0, count: Equalizer.bandCount)
        equalizerPreset = nil
    }

    private func changed(_ key: String, _ value: Any) {
        guard !isLoading else { return }
        defaults.set(value, forKey: key)
        onChange?()
    }
}

/// VLC's 10-band equalizer: band frequencies and built-in presets.
enum Equalizer {
    static let bandCount = 10
    static let frequencies: [Float] = VLCAudioEqualizer().bands.map(\.frequency)
    static let presetNames: [String] = VLCAudioEqualizer.presets.map(\.name)

    static func preset(at index: Int) -> (preamp: Float, bands: [Float])? {
        guard VLCAudioEqualizer.presets.indices.contains(index) else { return nil }
        let equalizer = VLCAudioEqualizer(preset: VLCAudioEqualizer.presets[index])
        return (equalizer.preAmplification, equalizer.bands.map(\.amplification))
    }

    /// A VLCKit equalizer holding these values.
    static func make(preamp: Float, bands: [Float]) -> VLCAudioEqualizer {
        let equalizer = VLCAudioEqualizer()
        equalizer.preAmplification = preamp
        for (band, value) in zip(equalizer.bands, bands) {
            band.amplification = value
        }
        return equalizer
    }

    static func label(for frequency: Float) -> String {
        frequency >= 1000 ? "\(Int(frequency / 1000)) KHz" : "\(Int(frequency)) Hz"
    }
}
