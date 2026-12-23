import Foundation

/// The Figma's Video › Colors filters that work in this VLCKit build. VLC only reads
/// video filters when it starts, so the player makes a new VLC instance when they
/// change (see `PlayerController`).
///
/// Left out, because VLCKit 4.0.0-b1 can't do them:
/// - the audio effects: its player only lets the equalizer set audio filters;
/// - sepia and posterize: its Core Image filters read settings the build doesn't
///   register, and crash;
/// - sharpen, banding removal, film grain, colour extraction and threshold, gradient
///   and cartoon: not in the build;
/// - crop in pixels: the croppadd filter fails to start.
struct VideoEffects: Codable, Equatable, Sendable {
    var negatesColors = false

    var isDefault: Bool { self == VideoEffects() }

    /// VLC's names for the filters that are on, in the order they're applied.
    var filters: [String] {
        var filters: [String] = []
        if negatesColors { filters.append("invert") }
        return filters
    }

    /// Options for a new VLC instance.
    var libraryOptions: [String] {
        filters.isEmpty ? [] : ["--video-filter=\(filters.joined(separator: ":"))"]
    }
}
