import Foundation
import Testing
@testable import CodaCore

// CUSTOM: coda02-port — regression coverage for bounded LXMC parsing and local-only fallback.
@Suite("LXMC playlist import")
struct LXMCPlaylistArchiveTests {
    @Test func parsesPlaylistAndPreservesUnmatchedTracksAsLocalOnly() throws {
        let data = Data(#"{"type":"playlist","data":{"name":"Mix","list":[{"name":"Song A","singer":"Artist A","source":"future_plugin","id":"plugin-1","interval":"03:21","meta":{"albumName":"Album A","picUrl":"https://example.com/cover.jpg","pluginFlag":7}}]}}"#.utf8)

        let contents = try LXMCPlaylistArchive.decodeContents(data)
        let track = try #require(contents.tracks.first?.localFavoriteTrack)

        #expect(contents.name == "Mix")
        #expect(track.isLocalOnly)
        #expect(track.name == "Song A")
        #expect(track.artistNames == "Artist A")
        #expect(track.album.name == "Album A")
        #expect(track.durationMS == 201_000)
    }

    @Test func recognizedNeteaseReferenceKeepsPlatformPlaybackHandle() throws {
        let data = Data(#"{"type":"playListPart_v2","data":{"name":"Set","list":[{"name":"Song B","singer":"Artist B","source":"wy","id":"12345","interval":180,"meta":{}}]}}"#.utf8)
        let reference = try #require(LXMCPlaylistArchive.decode(data).first)
        let track = try #require(reference.localFavoriteTrack)

        #expect(!track.isLocalOnly)
        #expect(track.platformSong?.source == .netease)
        #expect(track.platformSong?.id == 12345)
        #expect(track.requiresOriginSource)

        let encoded = try JSONEncoder().encode(track)
        let restored = try JSONDecoder().decode(Track.self, from: encoded)
        #expect(restored.requiresOriginSource)

        var legacyObject = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyObject.removeValue(forKey: "requiresOriginSource")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacyTrack = try JSONDecoder().decode(Track.self, from: legacyData)
        #expect(!legacyTrack.requiresOriginSource)
        #expect(track.durationMS == 180_000)
    }

    @Test func rejectsUnknownAndMalformedPlaylistFiles() {
        let unsupported = Data(#"{"type":"settings_v2","data":{}}"#.utf8)
        #expect(throws: LXMCPlaylistArchiveError.self) {
            try LXMCPlaylistArchive.decode(unsupported)
        }
        #expect(throws: LXMCPlaylistArchiveError.self) {
            try LXMCPlaylistArchive.decode(Data([0x1f, 0x8b, 0x00]))
        }
    }
}

@Suite("LXMC favorites import")
@MainActor
struct LXMCFavoritesImportTests {
    @Test func importsValidTracksAndReportsIncompleteRows() throws {
        let storageURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("coda-lxmc-import-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: storageURL) }
        let store = LocalTrackFavoritesStore(storageURL: storageURL)
        let references = [
            LXMCTrackReference(name: "Unmatched", singer: "Artist", source: "not_installed"),
            LXMCTrackReference(name: "Incomplete", singer: ""),
        ]

        let summary = try LXMCPlaylistImporter.addToLocalFavorites(references, store: store) { _, _ in }

        #expect(summary.imported == 1)
        #expect(summary.localOnly == 1)
        #expect(summary.skippedIncomplete == 1)
        #expect(store.tracks.count == 1)
        #expect(store.tracks[0].isLocalOnly)
    }
}
