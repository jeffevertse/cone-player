import AppKit
import SwiftUI

/// What Add Subtitles was chosen for: one video, or a folder's or playlist's videos.
struct SubtitleRequest: Identifiable {
    let id = UUID()
    let videos: [MediaItem]
    /// Where the videos are, for the dialog's heading ("S01", a playlist's name).
    let place: String
    var isSingleFile: Bool { videos.count == 1 }
}

/// The Figma's "Add Subtitles" dialog. For several videos: each video beside the
/// subtitle file matched to it by name. For one: its subtitle files, ticked to use.
struct AddSubtitlesSheet: View {
    let request: SubtitleRequest

    @Environment(SubtitleStore.self) private var store
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    /// Subtitle files found in what was chosen.
    @State private var found: [URL] = []
    /// Several videos: the file picked for each.
    @State private var matches: [URL: URL] = [:]
    /// One video: its files and whether each is ticked.
    @State private var ticked: [URL: Bool] = [:]
    @State private var fileList: [URL] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Subtitles")
                .font(.inter(16, .medium))
                .foregroundStyle(Theme.textBright)
            HStack {
                Text(request.isSingleFile ? "To “\(request.videos[0].fileName)”" : "To \(request.videos.count) videos in \(request.place)")
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button(request.isSingleFile ? "Choose Subtitle Files…" : "Choose Subtitles…", action: choose)
                    .accessibilityIdentifier("subtitles.choose")
            }
            .font(.inter(13))

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if request.isSingleFile { singleFileList } else { videoList }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 320)
            .padding(10)
            .background(Theme.well, in: .rect(cornerRadius: 6))

            Text(hint)
                .font(.inter(12))
                .foregroundStyle(Theme.textMuted)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("subtitles.save")
            }
        }
        .padding(24)
        .frame(width: 640)
        .background(Theme.bar)
        .onAppear {
            if request.isSingleFile {
                fileList = store.subtitles(for: request.videos[0]).map { $0.resolve() }
                for url in fileList { ticked[url] = true }
            }
        }
    }

    private var hint: String {
        if request.isSingleFile {
            return L("Ticked files load each time this video plays, besides any VLC finds next to it.")
        }
        return found.isEmpty
            ? L("Choose a folder or files: each video gets the subtitle with its name or episode number.")
            : L("\(matches.count) of \(request.videos.count) videos matched. Pick another file for any of them.")
    }

    // MARK: Lists

    private var videoList: some View {
        ForEach(request.videos) { video in
            HStack {
                Text(video.fileName)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Picker("Subtitle for \(video.fileName)", selection: Binding(
                    get: { matches[video.url] },
                    set: { matches[video.url] = $0 }
                )) {
                    Text("None").tag(URL?.none)
                    ForEach(found, id: \.self) { Text($0.lastPathComponent).tag(URL?.some($0)) }
                }
                .labelsHidden()
                .frame(width: 280)
                .disabled(found.isEmpty)
            }
            .font(.inter(13))
            .frame(minHeight: 26)
        }
    }

    @ViewBuilder private var singleFileList: some View {
        if fileList.isEmpty {
            Text("No subtitle files yet.")
                .font(.inter(13))
                .foregroundStyle(Theme.textMuted)
        }
        ForEach(fileList, id: \.self) { url in
            Toggle(isOn: Binding(get: { ticked[url] ?? false }, set: { ticked[url] = $0 })) {
                Text(url.lastPathComponent)
                    .font(.inter(13))
                    .foregroundStyle(Theme.textPrimary)
            }
            .toggleStyle(.checkbox)
            .accessibilityIdentifier("subtitles.file.\(url.lastPathComponent)")
        }
    }

    // MARK: Actions

    private func choose() {
        // UI tests can't drive the Open panel, which runs outside the app: they name a folder.
        if UITesting.isEnabled, let folder = ProcessInfo.processInfo.environment["UITestSubtitleFolder"] {
            add(Self.subtitleFiles(in: URL(fileURLWithPath: folder)))
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = !request.isSingleFile
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = []
        panel.prompt = L("Choose")
        panel.message = request.isSingleFile ? L("Choose subtitle files.") : L("Choose a folder of subtitles, or the files.")
        panel.directoryURL = request.videos.first.map { $0.url.deletingLastPathComponent() }
        guard panel.runModal() == .OK else { return }
        add(panel.urls.flatMap(Self.subtitleFiles))
    }

    private func add(_ files: [URL]) {
        if request.isSingleFile {
            for url in files where !fileList.contains(url) {
                fileList.append(url)
                ticked[url] = true
            }
        } else {
            found = Array(Set(found + files)).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            let new = SubtitleMatcher.match(
                videos: request.videos.map(\.url).filter { matches[$0] == nil },
                subtitles: found.filter { !matches.values.contains($0) },
                preferredLanguage: player.settings.preferredSubtitleLanguage
            )
            matches.merge(new) { old, _ in old }
        }
    }

    /// The subtitle files in a chosen folder (and its subfolders), or the file itself.
    private static func subtitleFiles(in url: URL) -> [URL] {
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            return SubtitleMatcher.isSubtitle(url) ? [url] : []
        }
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return (enumerator?.allObjects as? [URL] ?? []).filter(SubtitleMatcher.isSubtitle)
    }

    private func save() {
        if request.isSingleFile {
            let video = request.videos[0]
            let chosen = fileList.filter { ticked[$0] == true }
            store.set(chosen, for: video)
            if video == player.current { player.addSubtitles(chosen) }
        } else {
            let pairs = Dictionary(uniqueKeysWithValues: request.videos.compactMap { video in
                matches[video.url].map { (video, $0) }
            })
            store.add(pairs)
            if let current = player.current, let subtitle = pairs[current] { player.addSubtitles([subtitle]) }
        }
        dismiss()
    }
}
