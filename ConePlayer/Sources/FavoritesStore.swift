import Foundation
import Observation

/// Files and streams marked Favorite (from their right-click menu or the control bar), most
/// recently marked first. Shared by every profile, like playlists.
@MainActor
@Observable
final class FavoritesStore {
    private(set) var references: [FileReference] = []
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "favorites"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([FileReference].self, from: data) {
            references = saved
        }
    }

    /// The favourites that still exist.
    var items: [MediaItem] {
        references.compactMap { FileReferenceResolver.shared.item(for: $0) }
    }

    func contains(_ item: MediaItem) -> Bool {
        references.contains { $0.path == item.key }
    }

    func toggle(_ item: MediaItem) {
        if contains(item) { remove(item) } else { add(item) }
    }

    func add(_ item: MediaItem) {
        guard !contains(item) else { return }
        references.insert(FileReference(url: item.url), at: 0)
        save()
    }

    func remove(_ item: MediaItem) {
        references.removeAll { $0.path == item.key }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(references) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
