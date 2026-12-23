import Foundation
import Testing
@testable import ConePlayer

struct AccentPaletteTests {
    @Test func orangeKeepsTheOriginalDesign() {
        let orange = AccentColor.orange.palette
        #expect(orange.fill == 0xD37918)
        #expect(orange.textDark == 0xD37918)
        #expect(orange.onFill == 0x161616)
        // The original dim (AB6314) and dark well (371F06), within rounding.
        #expect(abs(Int(orange.dim >> 16) - 0xAB) <= 1 && abs(Int((orange.dim >> 8) & 0xFF) - 0x63) <= 1)
        #expect(abs(Int(orange.wellDark >> 16) - 0x37) <= 1)
    }

    @Test(arguments: AccentColor.allCases)
    func everyAccentStaysReadable(_ color: AccentColor) {
        let palette = color.palette
        #expect(AccentPalette.contrast(palette.textLight, 0xF2F2F2) >= 4.5)
        #expect(AccentPalette.contrast(palette.textDark, 0x0E0E0E) >= 4.5)
        // Button text: at least large-text contrast on every fill.
        #expect(AccentPalette.contrast(palette.onFill, palette.fill) >= 3)
    }

    @Test func contrastMatchesWCAG() {
        #expect(abs(AccentPalette.contrast(0x000000, 0xFFFFFF) - 21) < 0.01)
        #expect(abs(AccentPalette.contrast(0x777777, 0x777777) - 1) < 0.01)
    }
}

@MainActor
struct OnboardingSettingsTests {
    @Test func newInstallsSeeTheWelcome() {
        let defaults = TemporaryDefaults()
        #expect(SettingsStore(defaults: defaults.defaults).hasSeenOnboarding == false)
    }

    @Test func earlierUsersDoNot() {
        let defaults = TemporaryDefaults()
        defaults.defaults.set("Dark", forKey: "appearance")
        #expect(SettingsStore(defaults: defaults.defaults).hasSeenOnboarding)
    }

    @Test func accentIsSavedAndApplied() {
        let defaults = TemporaryDefaults()
        let settings = SettingsStore(defaults: defaults.defaults)
        settings.accentColor = .blue
        #expect(CurrentAccent.shared.palette == AccentColor.blue.palette)
        #expect(SettingsStore(defaults: defaults.defaults).accentColor == .blue)
        settings.accentColor = .orange
    }
}
