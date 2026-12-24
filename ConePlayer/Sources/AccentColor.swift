import AppKit
import Observation
import SwiftUI

/// The nine accent colours from the Figma's onboarding ("Select your preferred theme and
/// color") and Settings › Global › Accent color. Orange is the original design.
enum AccentColor: String, CaseIterable, Identifiable, Sendable {
    case orange, red, gold, green, cyan, blue, purple, pink, graphite

    var id: Self { self }

    var hex: UInt32 {
        switch self {
        case .orange: 0xD37918
        case .red: 0xE15032
        case .gold: 0xC49E23
        case .green: 0x19A234
        case .cyan: 0x18AAD3
        case .blue: 0x185DD3
        case .purple: 0x8E42FF
        case .pink: 0xF052B3
        case .graphite: 0xAFAFAF
        }
    }

    @MainActor var name: String {
        switch self {
        case .orange: L("Orange")
        case .red: L("Red")
        case .gold: L("Gold")
        case .green: L("Green")
        case .cyan: L("Cyan")
        case .blue: L("Blue")
        case .purple: L("Purple")
        case .pink: L("Pink")
        case .graphite: L("Graphite")
        }
    }

    /// The shades the app draws with, worked out from the one colour so each keeps the
    /// original's proportions and contrast.
    var palette: AccentPalette { AccentPalette(hex) }
}

struct AccentPalette: Equatable {
    /// Buttons, the progress thumb, the played part of the bar.
    let fill: UInt32
    /// Text and small icons, readable (4.5:1) on the canvas in each appearance.
    let textLight: UInt32
    let textDark: UInt32
    /// Played waveform bars.
    let dim: UInt32
    /// The played part of the progress track.
    let wellLight: UInt32
    let wellDark: UInt32
    /// Text and glyphs on a filled button: dark or white, whichever reads better.
    let onFill: UInt32

    init(_ hex: UInt32) {
        fill = hex
        textLight = Self.adjust(hex, toContrast: 4.5, against: 0xF2F2F2, towards: 0x000000)
        textDark = Self.adjust(hex, toContrast: 4.5, against: 0x0E0E0E, towards: 0xFFFFFF)
        // The original orange's dim and well are 81% and 26% of it.
        dim = Self.mix(hex, 0x000000, 0.19)
        wellDark = Self.mix(hex, 0x000000, 0.74)
        wellLight = Self.mix(hex, 0xFFFFFF, 0.75)
        let dark: UInt32 = 0x161616
        onFill = Self.contrast(hex, dark) >= Self.contrast(hex, 0xFFFFFF) ? dark : 0xFFFFFF
    }

    /// Mixes `amount` of `other` into `hex`.
    static func mix(_ hex: UInt32, _ other: UInt32, _ amount: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let a = Double((hex >> shift) & 0xFF), b = Double((other >> shift) & 0xFF)
            return UInt32((a + (b - a) * amount).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    /// Moves `hex` towards black or white until it reaches `ratio` against `background`.
    static func adjust(_ hex: UInt32, toContrast ratio: Double, against background: UInt32, towards target: UInt32) -> UInt32 {
        var amount = 0.0
        var color = hex
        while contrast(color, background) < ratio && amount < 1 {
            amount += 0.02
            color = mix(hex, target, amount)
        }
        return color
    }

    /// WCAG contrast ratio between two sRGB colours.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}

/// The accent in use. Views reading `Theme.accent` redraw when it changes, because
/// Observation tracks this property through Theme's accessors.
@MainActor
@Observable
final class CurrentAccent {
    static let shared = CurrentAccent()
    var color: AccentColor = .orange {
        didSet { palette = color.palette }
    }
    private(set) var palette = AccentColor.orange.palette
}
