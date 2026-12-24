import SwiftUI

struct LibraryScreen: View {
    @Environment(PlayerController.self) private var player
    @Environment(MediaLibrary.self) private var library
    @Environment(Navigation.self) private var navigation
    @Environment(PlaybackHistory.self) private var history
    @Environment(PlaylistStore.self) private var playlists
    @Environment(FavoritesStore.self) private var favorites
    @Environment(AudioTrackStore.self) private var audioTracks
    @Environment(NetworkBrowser.self) private var browser
    @Environment(MediaInfoStore.self) private var mediaInfo
    @State private var query = ""
    @State private var isFullScreen = false
    /// The sort chosen in each section; unset means the section's default.
    @State private var sorts: [LibrarySection: LibrarySort] = [:]
    /// The file whose Properties sheet is open.
    @State private var propertiesItem: MediaItem?
    /// Files waiting to go into a playlist that's being created.
    @State private var newPlaylistItems: [MediaItem]?

    private var section: LibrarySection { navigation.section }
    /// Saved in Settings › Interface, so the choice sticks.
    private var layout: SettingsStore.LibraryLayout { player.settings.libraryLayout }

    /// The open playlist, when in Playlists and one is selected.
    private var openPlaylist: Playlist? {
        guard section == .playlists, let id = navigation.folderPath.first.flatMap(UUID.init(uuidString:)) else { return nil }
        return playlists.playlist(id)
    }

    private var sectionItems: [MediaItem] {
        switch section {
        case .videos: library.videos
        case .music: library.music
        case .home: library.videos + library.music
        case .recent: history.recentItems
        case .network: history.recentItems.filter(\.isStream)
        case .playlists: openPlaylist.map { playlists.items(in: $0.id) } ?? []
        }
    }

    /// Files to show: the current folder, Recent or the open playlist, or search matches.
    private var items: [MediaItem] {
        let visible: [MediaItem]
        if !query.isEmpty {
            visible = sectionItems.filter { Self.searchKey($0.fileName).contains(Self.searchKey(query)) }
        } else if section.hasFolders {
            visible = sectionItems.filter { $0.folderPath == navigation.folderPath }
        } else {
            visible = sectionItems
        }
        return sorted(visible)
    }

    // MARK: Sorting

    /// Recent and playlists have an order of their own to keep.
    private var hasOriginalOrder: Bool { section == .recent || section == .playlists }
    /// Artist, album, track and disc are for music, not Videos.
    private var offersMusicTags: Bool { section != .videos }

    private var sortGroups: [[LibrarySort]] {
        LibrarySort.groups(includesOriginal: hasOriginalOrder, includesMusicTags: offersMusicTags)
    }

    private var sort: LibrarySort {
        let chosen = sorts[section] ?? (hasOriginalOrder ? .original : .titleAscending)
        return sortGroups.joined().contains(chosen) ? chosen : .titleAscending
    }

    private var sortBinding: Binding<LibrarySort> {
        Binding(get: { sort }, set: { sorts[section] = $0 })
    }

    private func sorted(_ items: [MediaItem]) -> [MediaItem] {
        sort.sorted(items, isWatched: isWatched, info: { mediaInfo.info[$0.url] })
    }

    private func isWatched(_ item: MediaItem) -> Bool {
        history.entry(for: item)?.isFinished == true
    }

    /// Subfolders of the current folder (none while searching).
    private var folders: [Folder] {
        guard query.isEmpty, section.hasFolders else { return [] }
        let path = navigation.folderPath
        let nested = sectionItems.filter { $0.folderPath.count > path.count && Array($0.folderPath.prefix(path.count)) == path }
        return Dictionary(grouping: nested) { $0.folderPath[path.count] }
            .map { name, contents in Folder(name: name, path: path + [name], items: contents) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// True for the top level of Playlists, which lists playlists instead of files.
    private var showsPlaylistList: Bool {
        section == .playlists && openPlaylist == nil && query.isEmpty
    }

    /// Home shows its own rows; while searching it searches Videos and Music.
    private var showsHome: Bool {
        section == .home && query.isEmpty
    }

    /// Network shows servers and streams, or a server's folder, rather than the item grid.
    private var showsNetwork: Bool {
        section == .network && query.isEmpty
    }

    /// Case-, accent- and separator-insensitive form, so "sync test" finds "sync-test.mp4".
    static func searchKey(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: "[-_.]+", with: " ", options: .regularExpression)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // In the window's header strip (see RootView).
            toolbar
            content
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { Theme.canvas.padding(.top, Theme.headerHeight) } // the header strip shows above
        .sheet(item: Binding(
            get: { newPlaylistItems.map(PendingPlaylist.init) },
            set: { newPlaylistItems = $0?.items }
        )) { pending in
            PlaylistNameSheet(title: "New Playlist", confirmTitle: "Create") { name in
                playlists.create(named: name, with: pending.items)
            }
        }
        .sheet(item: $propertiesItem) { item in
            PropertiesSheet(item: item)
        }
        // Artist, album, track and disc come from the files' tags, read when first needed.
        .task(id: sort.needsInfo ? sectionItems.map(\.key) : []) {
            if sort.needsInfo { await mediaInfo.load(sectionItems) }
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 20) {
            HStack(spacing: 12) {
                IconButton("arrow.left", label: "Back", tint: navigation.canGoBack ? Theme.textSecondary : Theme.separator) {
                    navigation.goBack()
                }
                .disabled(!navigation.canGoBack)
                .keyboardShortcut("[", modifiers: .command)
                IconButton("arrow.right", label: "Forward", tint: navigation.canGoForward ? Theme.textSecondary : Theme.separator) {
                    navigation.goForward()
                }
                .disabled(!navigation.canGoForward)
                .keyboardShortcut("]", modifiers: .command)
            }
            Breadcrumb()
            Spacer()
            if !showsHome && !showsNetwork {
                Text("^[\(showsPlaylistList ? playlists.playlists.count : items.count + folders.count) item](inflect: true)")
                    .font(.inter(14))
                    .foregroundStyle(Theme.textMuted)
            }

            if let playlist = openPlaylist, !items.isEmpty {
                IconButton("play", label: "Play All") { play(items[0]) }
                playlistMenu(playlist)
            }
            if section == .network {
                IconButton("plus", label: "Open Network Stream") { navigation.isOpeningStream = true }
            }
            if section == .recent && !items.isEmpty {
                Button("Clear") { history.clear() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.textSecondary)
                    .focusEffectDisabled()
            }

            if !showsPlaylistList && !showsHome && !showsNetwork {
                Menu {
                    ForEach(Array(sortGroups.enumerated()), id: \.offset) { index, group in
                        if index > 0 { Divider() }
                        Picker("Sort By", selection: sortBinding) {
                            ForEach(group) { Text(sortTitle($0)).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .tint(Theme.textSecondary)
                .fixedSize()
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Sort")

                IconButton(layout == .grid ? "list.bullet" : "square.grid.2x2",
                           label: layout == .grid ? "Show as List" : "Show as Grid") {
                    player.settings.libraryLayout = layout == .grid ? .list : .grid
                }
            }
            SearchField(text: $query, isFocused: Bindable(navigation).isSearchFocused)
            IconButton(isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       label: isFullScreen ? "Exit Full Screen" : "Enter Full Screen") {
                NSApp.keyWindow?.toggleFullScreen(nil)
            }
            .accessibilityIdentifier("topbar.fullScreen")
        }
        .frame(height: Theme.headerHeight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.header")
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { _ in
            isFullScreen = false
        }
    }

    /// Names the original order after what it is.
    private func sortTitle(_ sort: LibrarySort) -> String {
        switch (sort, section) {
        case (.original, .recent): L("Recently Played")
        case (.original, .playlists): L("Playlist Order")
        default: sort.title
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if showsHome {
            HomeView()
        } else if showsNetwork {
            if let last = navigation.folderPath.last, let url = URL(string: last) {
                NetworkFolder(url: url) { item, queue in playQueued(item, queue) }
            } else {
                NetworkHome(streams: items) { item, queue in playQueued(item, queue) }
                    .onAppear { browser.start() }
            }
        } else if showsPlaylistList {
            PlaylistList()
        } else if items.isEmpty && folders.isEmpty {
            ContentUnavailableView {
                Label(emptyTitle, systemImage: section.systemImage)
            } description: {
                Text(emptyDescription)
            }
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                switch layout {
                case .grid:
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 20)], spacing: 40) {
                        ForEach(folders) { folder in
                            FolderCard(folder: folder) { navigation.showFolder(folder.path) }
                                .contextMenu { folderMenu(folder) }
                        }
                        ForEach(items) { item in
                            MediaCard(item: item, isCurrent: item == player.current) { play(item) }
                                .contextMenu { itemMenu(item) }
                        }
                    }
                    .padding(.vertical, 20)
                case .list:
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 20, alignment: .leading)], spacing: 10) {
                        ForEach(folders) { folder in
                            FolderRow(folder: folder) { navigation.showFolder(folder.path) }
                                .contextMenu { folderMenu(folder) }
                        }
                        ForEach(items) { item in
                            MediaRow(item: item, isCurrent: item == player.current) { play(item) }
                                .contextMenu { itemMenu(item) }
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
            .scrollIndicators(.never)
            // Keep the last row clear of the miniplayer.
            .contentMargins(.bottom, player.current == nil || !player.settings.showsMiniplayer ? 0 : 340, for: .scrollContent)
        }
    }

    private var emptyTitle: String {
        if library.isScanning && section.hasFolders { return L("Scanning…") }
        if !query.isEmpty { return L("No Results") }
        switch section {
        case .home: return L("No Results")
        case .recent: return L("No Recent Items")
        case .network: return L("No Network Streams")
        case .playlists: return L("Empty Playlist")
        default: return L("No \(section.title)")
        }
    }

    private var emptyDescription: String {
        if !query.isEmpty { return L("Nothing matches “\(query)”.") }
        switch section {
        case .videos: return L("Add files to your Movies folder, drop a file here, or use Add item.")
        case .music: return L("Add files to your Music folder, drop a file here, or use Add item.")
        case .home: return L("Nothing matches.")
        case .recent: return L("Files you play show up here.")
        case .network: return L("Choose File › Open Network Stream… (⌘N) or the + button to play a URL.")
        case .playlists: return L("Right-click a file and choose Add to Playlist.")
        }
    }

    // MARK: Menus

    @ViewBuilder private func itemMenu(_ item: MediaItem) -> some View {
        Button("Play") { play(item) }
        Button("Add to Queue") { player.addToQueue([item]) }
        if !item.isStream {
            Button(isWatched(item) ? "Mark as Unwatched" : "Mark as Watched") {
                if isWatched(item) { history.markUnwatched(item) } else { history.markFinished(item) }
            }
        }
        Button(favorites.contains(item) ? "Remove from Favorites" : "Add to Favorites") { favorites.toggle(item) }
        addToPlaylistMenu([item])
        Divider()
        if item.isStream {
            Button("Copy URL") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.absoluteString, forType: .string)
            }
        } else {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
        }
        if let source = libraryCopy(of: item) {
            Button("Go to Folder") { goToFolder(of: source) }
        }
        if item.kind == .video && !item.isStream {
            Button("Add Subtitles…") {
                navigation.subtitleRequest = SubtitleRequest(videos: [item], place: item.folderName)
            }
            Button("Add Audio Track…") { audioTracks.chooseFiles(for: item, player: player) }
            if !audioTracks.tracks(for: item).isEmpty {
                Button("Remove Added Audio Tracks") { audioTracks.removeAll(from: item) }
            }
        }
        Button("Properties…") { propertiesItem = item }
        if let playlist = openPlaylist {
            Divider()
            Button("Remove from Playlist", role: .destructive) { playlists.remove(item, from: playlist.id) }
        }
        if section == .recent {
            Divider()
            Button("Remove from Recent", role: .destructive) { history.remove(item) }
        }
    }

    @ViewBuilder private func folderMenu(_ folder: Folder) -> some View {
        let contents = sorted(folder.items)
        Button("Play") { if let first = contents.first { playQueued(first, contents) } }
        Button("Shuffle") {
            let shuffled = contents.shuffled()
            if let first = shuffled.first { playQueued(first, shuffled) }
        }
        Button("Add to Queue") { player.addToQueue(contents) }
        addToPlaylistMenu(contents)
        Divider()
        let videos = contents.filter { $0.kind == .video && !$0.isStream }
        if !videos.isEmpty {
            Button("Add Subtitles…") {
                navigation.subtitleRequest = SubtitleRequest(videos: videos, place: folder.name)
            }
        }
        if let url = folder.url {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        Button("Rescan Library") { library.rescan() }
    }

    private func addToPlaylistMenu(_ items: [MediaItem]) -> some View {
        Menu("Add to Playlist") {
            ForEach(playlists.playlists) { playlist in
                Button(playlist.name) { playlists.add(items, to: playlist.id) }
                    .disabled(playlist.id == openPlaylist?.id)
            }
            if !playlists.playlists.isEmpty { Divider() }
            Button("New Playlist…") { newPlaylistItems = items }
        }
    }

    /// The item as found in Videos or Music, when it isn't already shown in its folder
    /// (as it is when browsing that folder rather than searching).
    private func libraryCopy(of item: MediaItem) -> MediaItem? {
        guard !item.isStream, !(section.hasFolders && query.isEmpty) else { return nil }
        let all = item.kind == .video ? library.videos : library.music
        return all.first { $0 == item }
    }

    private func goToFolder(of item: MediaItem) {
        query = ""
        navigation.section = item.kind == .video ? .videos : .music
        navigation.showFolder(item.folderPath)
    }

    private func playlistMenu(_ playlist: Playlist) -> some View {
        PlaylistActions(playlist: playlist) {
            Image(systemName: "ellipsis")
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 30, height: 28)
        } onDelete: {
            navigation.showFolder([])
        }
    }

    private func play(_ item: MediaItem) {
        playQueued(item, items)
    }

    private func playQueued(_ item: MediaItem, _ queue: [MediaItem]) {
        player.play(item, in: queue)
        navigation.screen = .player
    }
}

/// Wraps the files for `.sheet(item:)`.
private struct PendingPlaylist: Identifiable {
    let items: [MediaItem]
    var id: [String] { items.map(\.key) }
}

// MARK: - Folders

struct Folder: Identifiable {
    let name: String
    let path: [String]
    /// Everything inside, including nested folders.
    let items: [MediaItem]
    var id: [String] { path }

    /// The folder on disk, worked out from a file inside: its parent folder, then up one
    /// level for each folder between this one and the file.
    var url: URL? {
        guard let item = items.first, item.url.isFileURL, item.folderPath.count >= path.count else { return nil }
        var url = item.url.deletingLastPathComponent()
        for _ in 0..<(item.folderPath.count - path.count) { url = url.deletingLastPathComponent() }
        return url
    }
}

/// "Videos ▶ Shows ▶ The Wand ▶ S01": each step but the last opens that folder.
private struct Breadcrumb: View {
    @Environment(Navigation.self) private var navigation
    @Environment(PlaylistStore.self) private var playlists
    @Environment(NetworkBrowser.self) private var browser

    /// Folder names as-is; Playlists' path holds playlist ids and Network's holds URLs.
    private func title(_ component: String) -> String {
        switch navigation.section {
        case .playlists:
            guard let id = UUID(uuidString: component) else { return component }
            return playlists.playlist(id)?.name ?? L("Playlist")
        case .network:
            return browser.names[component] ?? URL(string: component)?.host() ?? component
        default:
            return component
        }
    }

    var body: some View {
        let path = navigation.folderPath
        HStack(spacing: 6) {
            crumb(navigation.section.title, isLast: path.isEmpty) { navigation.showFolder([]) }
            ForEach(Array(path.enumerated()), id: \.offset) { index, name in
                Text("▶")
                    .font(.inter(8))
                    .foregroundStyle(Theme.separator)
                    .accessibilityHidden(true)
                crumb(title(name), isLast: index == path.count - 1) { navigation.showFolder(Array(path.prefix(index + 1))) }
            }
        }
        .lineLimit(1)
    }

    private func crumb(_ title: String, isLast: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.inter(16, isLast ? .semibold : .regular))
                .foregroundStyle(isLast ? Theme.textPrimary : Theme.textSecondary)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityIdentifier(isLast ? "breadcrumb.current" : "breadcrumb.\(title)")
        // Not .disabled: that would grey out the current folder's name.
        .allowsHitTesting(!isLast)
        .accessibilityAddTraits(isLast ? .isSelected : [])
    }
}

private struct FolderCard: View {
    let folder: Folder
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 20) {
                ZStack {
                    if let first = folder.items.first {
                        Thumbnail(item: first)
                            .opacity(0.35)
                    } else {
                        Theme.thumbnail
                    }
                    Image(systemName: "folder.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(Theme.textSecondary)
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                HStack {
                    Text(folder.name)
                        .font(.inter(16))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(folder.items.count)")
                        .font(.inter(14))
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("Open folder \(folder.name), \(folder.items.count) items")
    }
}

private struct FolderRow: View {
    let folder: Folder
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "folder")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 20, height: 20)
                Text(folder.name)
                    .font(.inter(14))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 22)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("Open folder \(folder.name)")
    }
}

// MARK: - Search

private struct SearchField: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    @FocusState private var focus: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textMuted)
                .accessibilityHidden(true)
            TextField("Search", text: $text)
                .textFieldStyle(.plain)
                .font(.inter(14))
                .foregroundStyle(Theme.textPrimary)
                .focused($focus)
                .onChange(of: isFocused) { _, newValue in focus = newValue }
                .onChange(of: focus) { _, newValue in isFocused = newValue }
                .onAppear { focus = isFocused }
        }
        .padding(.horizontal, 8)
        .frame(width: 325, height: 34)
        .background(Theme.field, in: .rect(cornerRadius: 6))
    }
}

// MARK: - Items

struct Thumbnail: View {
    let item: MediaItem
    var cornerRadius: CGFloat = 12
    @Environment(ThumbnailStore.self) private var thumbnails

    var body: some View {
        ZStack {
            Theme.thumbnail
            if let image = thumbnails.images[item.url] {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: item.isStream ? "dot.radiowaves.left.and.right" : item.kind == .video ? "film" : "music.note")
                    .font(.system(size: cornerRadius > 6 ? 24 : 10))
                    .foregroundStyle(Theme.separator)
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
        // Streams have no local file for Quick Look to preview.
        .task(id: item.url) { if !item.isStream { await thumbnails.load(item) } }
        .accessibilityHidden(true)
    }
}

/// Name color: orange while playing, dimmed once watched (as in the Figma).
@MainActor private func nameColor(isCurrent: Bool, entry: PlaybackHistory.Entry?) -> Color {
    if isCurrent { return Theme.accentText }
    return entry?.isFinished == true ? Theme.textMuted : Theme.textPrimary
}

struct MediaCard: View {
    let item: MediaItem
    let isCurrent: Bool
    let action: () -> Void
    @State private var isHovering = false
    @Environment(PlaybackHistory.self) private var history

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 20) {
                Thumbnail(item: item)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        if let progress = history.entry(for: item)?.progress, progress > 0 {
                            GeometryReader { proxy in
                                Theme.accent
                                    .frame(width: proxy.size.width * progress, height: 4)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                            }
                            .clipShape(.rect(cornerRadius: 12))
                            .accessibilityHidden(true)
                        }
                    }
                    .overlay {
                        if isHovering {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.onAccent)
                                .frame(width: 54, height: 28)
                                .background(Theme.accent, in: .rect(cornerRadius: 6))
                        }
                    }
                Text(item.fileName)
                    .font(.inter(16))
                    .foregroundStyle(nameColor(isCurrent: isCurrent, entry: history.entry(for: item)))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel("Play \(item.title)")
    }
}

private struct MediaRow: View {
    let item: MediaItem
    let isCurrent: Bool
    let action: () -> Void
    @Environment(PlaybackHistory.self) private var history

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Thumbnail(item: item, cornerRadius: 3)
                    .frame(width: 20, height: 20)
                    .overlay(alignment: .bottomLeading) {
                        if let progress = history.entry(for: item)?.progress, progress > 0 {
                            Theme.accent.frame(width: 20 * progress, height: 2).offset(y: 3)
                        }
                    }
                Text(item.fileName)
                    .font(.inter(14))
                    .foregroundStyle(nameColor(isCurrent: isCurrent, entry: history.entry(for: item)))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .frame(height: 22)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(item.title)")
    }
}
