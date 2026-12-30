import Combine
import Foundation

// CUSTOM: coda17-port

// CUSTOM: coda02-port — local song favorites are kept separate from Coda-17's external playlist/album bookmark store.
@MainActor
final class LocalTrackFavoritesStore: ObservableObject {
    static let shared = LocalTrackFavoritesStore()

    @Published private(set) var tracks: [Track] = []
    @Published private(set) var loadError: String?

    private let storageURL: URL

    init(storageURL: URL = CodaDirectories.applicationSupport("local-favorites.json")) {
        self.storageURL = storageURL
        reload()
    }

    func reload() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            tracks = []
            loadError = nil
            return
        }
        do {
            tracks = try JSONDecoder().decode([Track].self, from: Data(contentsOf: storageURL))
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    func contains(_ track: Track) -> Bool {
        tracks.contains { $0.identityKey == track.identityKey }
    }

    func add(_ track: Track) throws {
        try add(contentsOf: [track])
    }

    func add(contentsOf additions: [Track]) throws {
        guard !additions.isEmpty else { return }
        var updated = tracks
        var existingIndices: [String: Int] = [:]
        for (index, track) in updated.enumerated() where existingIndices[track.identityKey] == nil {
            existingIndices[track.identityKey] = index
        }

        var imported: [Track] = []
        var importedIndices: [String: Int] = [:]
        for track in additions {
            let key = track.identityKey
            if let index = existingIndices[key] {
                updated[index] = track
            } else if let index = importedIndices[key] {
                imported[index] = track
            } else {
                importedIndices[key] = imported.count
                imported.append(track)
            }
        }
        try save(imported + updated)
    }

    func remove(_ track: Track) throws {
        try save(tracks.filter { $0.identityKey != track.identityKey })
    }

    private func save(_ updated: [Track]) throws {
        try FileManager.default.createDirectory(
            at: storageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(updated).write(to: storageURL, options: .atomic)
        tracks = updated
        loadError = nil
    }
}
