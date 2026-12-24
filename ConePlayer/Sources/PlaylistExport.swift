import SwiftUI
import UniformTypeIdentifiers

/// Export Playlist…: a playlist as an extended M3U file (UTF-8, .m3u8), which VLC, Music,
/// IINA and most players open. Files are written as absolute paths, streams as URLs.
struct M3UDocument: FileDocument {
    /// macOS's M3U type, which covers .m3u8 too.
    static let m3u8 = UTType(filenameExtension: "m3u8", conformingTo: .m3uPlaylist) ?? .m3uPlaylist
    static let readableContentTypes: [UTType] = [m3u8]

    let text: String

    init(name: String, paths: [String]) {
        text = Self.m3u(name: name, paths: paths)
    }

    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents.map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }

    /// `#EXTM3U`, the playlist's name, then a title line and the path for each entry.
    static func m3u(name: String, paths: [String]) -> String {
        var lines = ["#EXTM3U", "#PLAYLIST:\(singleLine(name))"]
        for path in paths {
            let title: String
            if path.contains("://"), let url = URL(string: path) {
                title = url.lastPathComponent.isEmpty ? (url.host() ?? path) : url.lastPathComponent
            } else {
                title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            }
            lines.append("#EXTINF:-1,\(singleLine(title))")
            lines.append(path)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func singleLine(_ text: String) -> String {
        text.components(separatedBy: .newlines).joined(separator: " ")
    }
}

extension View {
    /// The save panel for File › Export Playlist…, shown while `navigation.playlistToExport` is set.
    func playlistExporter(_ navigation: Navigation) -> some View {
        let playlist = navigation.playlistToExport
        return fileExporter(
            isPresented: Binding(
                get: { navigation.playlistToExport != nil },
                set: { if !$0 { navigation.playlistToExport = nil } }
            ),
            document: playlist.map { M3UDocument(name: $0.name, paths: $0.files.map(\.path)) },
            contentType: M3UDocument.m3u8,
            defaultFilename: playlist.map { "\($0.name).m3u8" }
        ) { _ in }
    }
}
