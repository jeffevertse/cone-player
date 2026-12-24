import Observation
import SwiftUI

/// The app's language: the Mac's own, or English or Dutch whatever the Mac uses.
/// Chosen in Settings › Interface; applies at once, without a relaunch.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case dutch = "nl"

    static let preferenceKey = "appLanguage"

    var id: String { rawValue }

    /// Each language is named in itself.
    @MainActor var name: String {
        switch self {
        case .system: L("Same as System")
        case .english: "English"
        case .dutch: "Nederlands"
        }
    }

    /// nil follows the Mac.
    var locale: Locale? {
        self == .system ? nil : Locale(identifier: rawValue)
    }
}

/// The chosen language, for code that needs a finished `String`. Observable, so a view
/// that reads a string from `L(_:)` while drawing redraws when the language changes.
@MainActor @Observable
final class Loc {
    static let shared = Loc()

    private(set) var language: AppLanguage

    /// Tests keep the choice in their own preferences, away from the real app's.
    @ObservationIgnored private let defaults = UITesting.isAnyTest ? UserDefaults(suiteName: UITesting.suite) ?? .standard : .standard

    private init() {
        // Unit tests check English text, whatever language the Mac uses.
        let fallback: AppLanguage = UITesting.isHostingUnitTests ? .english : .system
        language = AppLanguage(rawValue: defaults.string(forKey: AppLanguage.preferenceKey) ?? "") ?? fallback
    }

    func set(_ language: AppLanguage) {
        self.language = language
        defaults.set(language.rawValue, forKey: AppLanguage.preferenceKey)
        // The menu bar and other system-drawn text follow the language the app was opened
        // in; this makes the next launch open in the chosen one.
        guard !UITesting.isAnyTest else { return }
        if let code = language.locale?.identifier {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
    }

    /// Formats numbers and dates. It doesn't pick the translation; `bundle` does.
    var locale: Locale { language.locale ?? .autoupdatingCurrent }

    /// The translations to use.
    var bundle: Bundle {
        guard let code = language.locale?.identifier,
              let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let localized = Bundle(path: path)
        else { return .main }
        return localized
    }
}

/// A translated string in the chosen language, for places that need a `String` rather than
/// a `LocalizedStringKey` (AppKit, accessibility values, sorting, composed text).
@MainActor
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: Loc.shared.bundle, locale: Loc.shared.locale)
}


/// Gives a scene the chosen language. Sheets and popovers inside it inherit it.
private struct AppLanguageEnvironment: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.locale, Loc.shared.locale)
    }
}

extension View {
    func appLanguage() -> some View { modifier(AppLanguageEnvironment()) }
}
