import Foundation
import Testing
@testable import ConePlayer

struct VideoEffectsTests {
    @Test func noFiltersByDefault() {
        #expect(VideoEffects().isDefault)
        #expect(VideoEffects().libraryOptions.isEmpty)
    }

    @Test func negateUsesVLCsInvertFilter() {
        var effects = VideoEffects()
        effects.negatesColors = true
        #expect(effects.libraryOptions == ["--video-filter=invert"])
    }

    @Test @MainActor func effectsAreSaved() {
        let defaults = TemporaryDefaults()
        let settings = SettingsStore(defaults: defaults.defaults)
        settings.videoEffects.negatesColors = true
        #expect(SettingsStore(defaults: defaults.defaults).videoEffects.negatesColors)
    }
}
