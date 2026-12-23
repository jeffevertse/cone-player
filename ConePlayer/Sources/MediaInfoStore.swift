import AVFoundation
import Observation

/// What a file says about itself: length, and for music its tags.
struct MediaInfo: Equatable, Sendable {
    var duration: Duration?
    var artist: String?
    var album: String?
    var trackNumber: Int?
    var discNumber: Int?
    var fileSize: Int64?
}

/// Reads and caches `MediaInfo` with AVFoundation, for sorting by artist, album, track
/// and disc, and for Properties. Files AVFoundation can't read (MKV, Ogg) get only a size.
@MainActor
@Observable
final class MediaInfoStore {
    private(set) var info: [URL: MediaInfo] = [:]
    @ObservationIgnored private var requested: Set<URL> = []

    func load(_ items: [MediaItem]) async {
        let urls = items.filter { !$0.isStream }.map(\.url).filter { requested.insert($0).inserted }
        guard !urls.isEmpty else { return }
        // A few files at a time: a big Music folder shouldn't open hundreds of assets at once.
        await withTaskGroup(of: (URL, MediaInfo).self) { group in
            var pending = urls[...]
            for _ in 0..<min(8, pending.count) {
                let url = pending.removeFirst()
                group.addTask { (url, await Self.read(url)) }
            }
            for await (url, result) in group {
                info[url] = result
                if let url = pending.popFirst() {
                    group.addTask { (url, await Self.read(url)) }
                }
            }
        }
    }

    private nonisolated static func read(_ url: URL) async -> MediaInfo {
        // Files reopened from a bookmark (Recent, playlists) need sandbox access.
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        var result = MediaInfo()
        result.fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
        let asset = AVURLAsset(url: url)
        guard let (length, metadata) = try? await asset.load(.duration, .metadata) else { return result }
        if length.isNumeric, length.seconds > 0 {
            result.duration = .milliseconds(Int64(length.seconds * 1000))
        }
        for item in metadata {
            guard let identifier = item.identifier else { continue }
            switch identifier {
            case .commonIdentifierArtist, .id3MetadataLeadPerformer, .iTunesMetadataArtist:
                if result.artist == nil { result.artist = (try? await item.load(.stringValue))?.nonEmpty }
            case .commonIdentifierAlbumName, .id3MetadataAlbumTitle, .iTunesMetadataAlbum:
                if result.album == nil { result.album = (try? await item.load(.stringValue))?.nonEmpty }
            case .id3MetadataTrackNumber, .iTunesMetadataTrackNumber:
                if result.trackNumber == nil { result.trackNumber = number(await item.loadValues()) }
            case .id3MetadataPartOfASet, .iTunesMetadataDiscNumber:
                if result.discNumber == nil { result.discNumber = number(await item.loadValues()) }
            default:
                break
            }
        }
        return result
    }

    private nonisolated static func number(_ values: (String?, Data?)) -> Int? {
        if let text = values.0 { return trackNumber(fromText: text) }
        if let data = values.1 { return trackNumber(fromITunesData: data) }
        return nil
    }

    /// ID3 writes "3" or "3/12".
    nonisolated static func trackNumber(fromText text: String) -> Int? {
        text.split(separator: "/").first.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// iTunes's trkn and disk atoms: two padding bytes, then the number and the total as
    /// big-endian 16-bit integers.
    nonisolated static func trackNumber(fromITunesData data: Data) -> Int? {
        guard data.count >= 4 else { return nil }
        let bytes = [UInt8](data)
        let number = Int(bytes[2]) << 8 | Int(bytes[3])
        return number > 0 ? number : nil
    }
}

private extension AVMetadataItem {
    /// The value as text, or else as raw data (iTunes stores track numbers as data).
    nonisolated func loadValues() async -> (String?, Data?) {
        if let text = try? await load(.stringValue) { return (text, nil) }
        return (nil, try? await load(.dataValue))
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
