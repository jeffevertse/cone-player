import AppKit
import SwiftUI

/// Design tokens for Cone Player.
enum Theme {
    // Dark values are from the VLC Redesign (Community) Figma. Light is a clean white:
    // grey only for the sidebar, fields, tracks and hairlines, with text at 4.5:1 or
    // better on every surface it sits on.

    // MARK: Surfaces
    static let canvas = Color(light: 0xFFFFFF, dark: 0x0E0E0E)        // window and library background
    static let panel = Color(light: 0xF7F7F8, dark: 0x191919)         // sidebar panel, control bar
    static let bar = Color(light: 0xFFFFFF, dark: 0x1B1B1B)           // top bar, miniplayer
    static let barStroke = Color(light: 0xEBEBED, dark: 0x222222)
    static let field = Color(light: 0xF2F2F4, dark: 0x151515)         // search field
    static let thumbnail = Color(light: 0xEFEFF1, dark: 0x171717)
    static let preview = Color(light: 0xE4E4E8, dark: 0x303030)
    static let well = Color(light: 0xE8E8EC, dark: 0x090909)          // progress and volume tracks
    static let wedge = Color(light: 0xD9D9DE, dark: 0x262626)
    static let settingsHeader = Color(light: 0xFFFFFF, dark: 0x090909) // Settings window's title strip
    static let selectedFill = Color(light: 0xE8E8EC, dark: 0x222222)  // selected settings category

    // MARK: Text and icons
    static let textPrimary = Color(light: 0x3A3A3F, dark: 0x969696)
    static let textSecondary = Color(light: 0x5C5C62, dark: 0x8F8F8F)
    static let textMuted = Color(light: 0x666669, dark: 0x6B6B6B)
    static let separator = Color(light: 0xC7C7CC, dark: 0x404040)
    static let textBright = Color(light: 0x1D1D1F, dark: 0xC6C6C6)
    static let selectedText = Color(light: 0x1D1D1F, dark: 0xEAEAEA)

    // MARK: Accent
    // The accent chosen in Settings › Interface (orange by default), from `CurrentAccent`.
    @MainActor private static var palette: AccentPalette { CurrentAccent.shared.palette }
    @MainActor static var accent: Color { Color(hex: palette.fill) }
    /// For text and small icons: adjusted per appearance so it stays readable (4.5:1).
    @MainActor static var accentText: Color { Color(light: palette.textLight, dark: palette.textDark) }
    @MainActor static var accentDim: Color { Color(hex: palette.dim) }                     // played waveform bars, thumbs
    @MainActor static var accentWell: Color { Color(light: palette.wellLight, dark: palette.wellDark) } // played part of the progress track
    /// Text and glyphs on an accent-coloured button.
    @MainActor static var onAccent: Color { Color(hex: palette.onFill) }

    /// VLC's volume ramp: green → yellow → orange → red (amplified).
    static let volumeGradient = Gradient(stops: [
        .init(color: Color(hex: 0x95D318), location: 0),
        .init(color: Color(hex: 0xB2A918), location: 0.58),
        .init(color: Color(hex: 0xD37918), location: 0.79),
        .init(color: Color(hex: 0xFF3737), location: 1),
    ])

    // MARK: Metrics
    static let topBarHeight: CGFloat = 40
    /// macOS centres the window’s traffic lights about 16pt below the top edge, so the top bar's
    /// row is this tall and pinned to the top: the mark, title and buttons line up with them.
    static let titleRowHeight: CGFloat = 32
    static let controlBarHeight: CGFloat = 54
    /// The header strip of the library and Settings windows.
    static let headerHeight: CGFloat = 50
    static let sidebarWidth: CGFloat = 217
}

extension Color {
    /// A color that follows the window's light or dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
    }

    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Font {
    /// Inter, bundled in Resources/Fonts, matching the Figma typography.
    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Inter", size: size).weight(weight)
    }
}

extension Duration {
    /// Formats as 00:02:10, the way the Figma control bar shows times.
    var clockString: String {
        let total = max(0, Int(components.seconds))
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }
}
