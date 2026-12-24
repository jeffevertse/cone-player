import SwiftUI

/// "Properties & Metadata" from the Figma's file menu: what the file is and where it is,
/// its tags, and how far it was played.
struct PropertiesSheet: View {
    let item: MediaItem

    @Environment(\.dismiss) private var dismiss
    @Environment(MediaInfoStore.self) private var mediaInfo
    @Environment(PlaybackHistory.self) private var history

    private var info: MediaInfo? { mediaInfo.info[item.url] }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Thumbnail(item: item, cornerRadius: 6)
                    .frame(width: 96, height: 54)
                Text(item.title)
                    .font(.inter(16, .medium))
                    .foregroundStyle(Theme.textBright)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                row("Kind", item.isStream ? L("Network stream") : item.kind == .video ? L("Video") : L("Audio"))
                row(item.isStream ? "URL" : "Location", item.isStream ? item.url.absoluteString : item.url.path)
                row("Size", info?.fileSize.map { $0.formatted(.byteCount(style: .file).locale(Loc.shared.locale)) })
                row("Length", info?.duration?.clockString)
                row("Artist", info?.artist)
                row("Album", info?.album)
                row("Track", info?.trackNumber.map(String.init))
                row("Disc", info?.discNumber.map(String.init))
                if !item.isStream, item.dateAdded != .distantPast {
                    row("Added", item.dateAdded.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Loc.shared.locale)))
                }
                row("Last played", history.entry(for: item)?.lastPlayed.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Loc.shared.locale)))
                row("Played", playedText)
            }

            HStack {
                Spacer()
                Button(action: { dismiss() }) {
                    Text("Done")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 16)
                        .frame(height: 32)
                        .background(Theme.accent, in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("properties.done")
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Theme.bar)
        .task { await mediaInfo.load([item]) }
    }

    private var playedText: String? {
        guard let entry = history.entry(for: item) else { return nil }
        if entry.isFinished { return L("Watched") }
        return entry.progress > 0 ? "\(Int((entry.progress * 100).rounded()))%" : nil
    }

    /// A label and value; left out when there's no value.
    @ViewBuilder private func row(_ label: LocalizedStringKey, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            GridRow {
                Text(label)
                    .font(.inter(13))
                    .foregroundStyle(Theme.textMuted)
                    .gridColumnAlignment(.trailing)
                Text(value)
                    .font(.inter(13))
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
