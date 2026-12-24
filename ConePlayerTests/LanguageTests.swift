import Foundation
import Testing
@testable import ConePlayer

/// English and Dutch are both in the app, and the language chosen in Settings picks the
/// translation at once, whatever language the Mac uses.
@MainActor
@Suite(.serialized)
struct LanguageTests {
    @Test(arguments: ["en", "nl"])
    func languageIsInTheApp(code: String) {
        #expect(Bundle.main.path(forResource: code, ofType: "lproj") != nil)
    }

    @Test func choosingALanguageTranslatesAtOnce() {
        let loc = Loc.shared
        let before = loc.language
        defer { loc.set(before) }

        loc.set(.dutch)
        #expect(L("Profiles") == "Profielen")
        #expect(SettingsView.Pane.playback.title == "Afspeelvoorkeuren")
        #expect(LibrarySection.videos.title == "Video's")
        // Numbers and dates follow the chosen language too.
        #expect(loc.locale.identifier == "nl")

        loc.set(.english)
        #expect(L("Profiles") == "Profiles")
        #expect(SettingsView.Pane.playback.title == "Playback Preferences")
        #expect(LibrarySection.videos.title == "Videos")
    }

    @Test func eachLanguageIsNamedInItself() {
        #expect(AppLanguage.english.name == "English")
        #expect(AppLanguage.dutch.name == "Nederlands")
    }

    @Test func dutchHasPluralItemCounts() {
        let loc = Loc.shared
        let before = loc.language
        defer { loc.set(before) }
        loc.set(.dutch)
        let one = String(localized: "^[\(1) item](inflect: true)", bundle: loc.bundle, locale: loc.locale)
        let many = String(localized: "^[\(3) item](inflect: true)", bundle: loc.bundle, locale: loc.locale)
        #expect(one == "1 onderdeel")
        #expect(many == "3 onderdelen")
    }
}
