import Foundation
import Testing
@testable import ConePlayer

/// Hiding the controls while a video plays.
@MainActor
struct ControlsVisibilityTests {
    private func makeControls(canHide: Bool = true) -> ControlsVisibility {
        let controls = ControlsVisibility()
        controls.canHide = { canHide }
        controls.delay = { .milliseconds(50) }
        return controls
    }

    @Test func hidesAfterThePointerRests() async throws {
        let controls = makeControls()
        controls.activity()
        #expect(!controls.isHidden)
        try await Task.sleep(for: .milliseconds(200))
        #expect(controls.isHidden)
        controls.activity()
        #expect(!controls.isHidden)
    }

    @Test func movingThePointerRestartsTheWait() async throws {
        let controls = makeControls()
        controls.delay = { .milliseconds(150) }
        controls.activity()
        try await Task.sleep(for: .milliseconds(100))
        controls.activity()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!controls.isHidden)
    }

    @Test func staysWhileThePointerIsOnABar() async throws {
        let controls = makeControls()
        controls.pointer(isOver: "bottom", true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(!controls.isHidden)
        controls.pointer(isOver: "bottom", false)
        try await Task.sleep(for: .milliseconds(200))
        #expect(controls.isHidden)
    }

    @Test func neverHidesWhenNotAllowed() async throws {
        let controls = makeControls(canHide: false)
        controls.activity()
        controls.hideNow()
        try await Task.sleep(for: .milliseconds(200))
        #expect(!controls.isHidden)
    }

    @Test func hideNowHidesAtOnce() {
        let controls = makeControls()
        controls.hideNow()
        #expect(controls.isHidden)
    }

    @Test func settingIsSaved() {
        let defaults = TemporaryDefaults()
        let settings = SettingsStore(defaults: defaults.defaults)
        #expect(settings.controlsAutoHide == .always)
        settings.controlsAutoHide = .fullScreenOnly
        settings.controlsHideDelay = 5
        let reloaded = SettingsStore(defaults: defaults.defaults)
        #expect(reloaded.controlsAutoHide == .fullScreenOnly)
        #expect(reloaded.controlsHideDelay == 5)
    }
}
