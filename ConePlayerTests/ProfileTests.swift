import Foundation
import Testing
@testable import ConePlayer

/// Profiles: named sets of all settings, switched from File › Profile.
@MainActor
struct ProfileTests {
    @Test func existingSettingsBecomeTheDefaultProfile() {
        let temporary = TemporaryDefaults()
        temporary.defaults.set(1.5, forKey: "playbackRate")
        let settings = SettingsStore(defaults: temporary.defaults)
        #expect(settings.profiles.map(\.name) == ["Default"])
        #expect(settings.activeProfile.name == "Default")
        #expect(settings.playbackRate == 1.5)
    }

    @Test func aNewProfileCopiesTheCurrentOneAndBecomesCurrent() {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        settings.playbackRate = 1.25
        settings.appearance = .light
        let movies = settings.createProfile(named: "Movies")
        #expect(settings.activeProfileID == movies.id)
        #expect(settings.playbackRate == 1.25)
        #expect(settings.appearance == .light)
    }

    @Test func eachProfileKeepsItsOwnSettings() throws {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        let defaultID = settings.activeProfileID
        settings.playbackRate = 1.5
        settings.isShuffled = true
        settings.controlBarLayout.style = .twoRows

        let music = settings.createProfile(named: "Music")
        settings.playbackRate = 1
        settings.isShuffled = false
        settings.controlBarLayout = .standard
        settings.isEqualizerEnabled = true
        settings.subtitleScale = 1.5

        settings.switchToProfile(defaultID)
        #expect(settings.playbackRate == 1.5)
        #expect(settings.isShuffled)
        #expect(settings.controlBarLayout.style == .twoRows)
        // Settings only the other profile changed are back to their defaults here.
        #expect(!settings.isEqualizerEnabled)
        #expect(settings.subtitleScale == 1)

        settings.switchToProfile(music.id)
        #expect(settings.playbackRate == 1)
        #expect(!settings.isShuffled)
        #expect(settings.isEqualizerEnabled)
        #expect(settings.subtitleScale == 1.5)
    }

    @Test func profilesAndTheCurrentOneAreRemembered() {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        let defaultID = settings.activeProfileID
        settings.jumpInterval = 30
        let shows = settings.createProfile(named: "Shows")
        settings.jumpInterval = 15

        let reloaded = SettingsStore(defaults: temporary.defaults)
        #expect(reloaded.profiles.map(\.name) == ["Default", "Shows"])
        #expect(reloaded.activeProfileID == shows.id)
        #expect(reloaded.jumpInterval == 15)
        reloaded.switchToProfile(defaultID)
        #expect(reloaded.jumpInterval == 30)
    }

    @Test func theWelcomeFlagBelongsToTheMacNotAProfile() {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        let defaultID = settings.activeProfileID
        settings.createProfile(named: "Work")
        settings.hasSeenOnboarding = true
        settings.switchToProfile(defaultID)
        #expect(settings.hasSeenOnboarding)
        #expect(!SettingsStore.profileKeys.contains("hasSeenOnboarding"))
    }

    @Test func everySavedSettingIsInAProfile() {
        // A setting added later must be added to `profileKeys` too, or it would be shared.
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        let before = Set(temporary.defaults.dictionaryRepresentation().keys)
        settings.resumeMode = .never
        settings.playbackRate = 2
        settings.jumpInterval = 5
        settings.autoPlayNext = false
        settings.repeatMode = .all
        settings.isShuffled = true
        settings.audioDelay = 10
        settings.preferredAudioLanguage = "nl"
        settings.isEqualizerEnabled = true
        settings.applyEqualizerPreset(1)
        settings.deinterlace = .on
        settings.aspectRatio = "4:3"
        settings.videoFit = .fill
        settings.isColorAdjustEnabled = true
        settings.brightness = 1.2
        settings.contrast = 1.2
        settings.saturation = 1.2
        settings.hue = 10
        settings.gamma = 1.2
        settings.appearance = .light
        settings.accentColor = AccentColor.allCases.last ?? .orange
        settings.startScreen = .music
        settings.libraryLayout = .list
        settings.showsMiniplayer = false
        settings.controlsAutoHide = .never
        settings.controlsHideDelay = 5
        settings.videoEffects.negatesColors = true
        settings.controlBarLayout.style = .twoRows
        settings.shortcuts.set(Shortcut("k", command: true), for: .stop)
        settings.savesHistory = false
        settings.hardwareDecoding = false
        settings.networkCaching = 2000
        settings.keepsStreamsInRecent = false
        settings.volumeStep = 10
        settings.subtitleDelay = 100
        settings.subtitleScale = 1.5
        settings.preferredSubtitleLanguage = "en"
        let written = Set(temporary.defaults.dictionaryRepresentation().keys).subtracting(before)
        #expect(written.subtracting(SettingsStore.profileKeys).isEmpty, "Not in a profile: \(written.subtracting(SettingsStore.profileKeys))")
    }

    @Test func namesStayUnique() {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        let first = settings.createProfile(named: "Movies")
        let second = settings.createProfile(named: "movies")
        #expect(first.name == "Movies")
        #expect(second.name == "movies 2")
        // Renaming to its own name in other case is allowed.
        settings.renameProfile(first.id, to: "MOVIES")
        #expect(settings.profiles.first { $0.id == first.id }?.name == "MOVIES")
        settings.renameProfile(first.id, to: "   ")
        #expect(settings.profiles.first { $0.id == first.id }?.name == "MOVIES")
    }

    @Test func theCurrentProfileCantBeDeleted() {
        let temporary = TemporaryDefaults()
        let settings = SettingsStore(defaults: temporary.defaults)
        let defaultID = settings.activeProfileID
        let work = settings.createProfile(named: "Work")
        settings.deleteProfile(work.id)
        #expect(settings.profiles.count == 2)
        settings.switchToProfile(defaultID)
        settings.deleteProfile(work.id)
        #expect(settings.profiles.map(\.name) == ["Default"])
        let reloaded = SettingsStore(defaults: temporary.defaults)
        #expect(reloaded.profiles.map(\.name) == ["Default"])
    }
}
