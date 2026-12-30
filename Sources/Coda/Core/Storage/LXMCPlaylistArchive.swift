#if os(iOS)
import CodaGzip
#endif
import Foundation

// CUSTOM: coda17-port
import UniformTypeIdentifiers

// CUSTOM: coda02-port — bounded LXMC parsing and import into Coda-17's separate local-track store.
struct LXMCTrackReference {
    let name: String
    let singer: String
    let id: String?
    let source: String?
    let durationMS: Int?
    let metadata: [String: Any]

    var localFavoriteTrack: Track? {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let artistNames = singer
            .components(separatedBy: CharacterSet(charactersIn: "/、,，;；&|"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let artistRefs = artistNames.map { ArtistRef(id: 0, name: $0) }
        let albumName = string(metadata["albumName"]) ?? string(metadata["album"]) ?? ""
        let coverURL = string(metadata["picUrl"]) ?? string(metadata["coverUrl"])
        let album = AlbumRef(id: 0, name: albumName, picUrl: coverURL)
        let identity = localIdentity
        let duration = max(0, durationMS ?? 0)

        if let song = providerSong(title: title, album: albumName, coverURL: coverURL, duration: duration) {
            return Track(id: song.id, song: song, artists: artistRefs, album: album,
                         requiresOriginSource: true)
        }
        let isLocalReference = source?.lowercased() == "local" && rawIdentifier != nil
        guard !artistNames.isEmpty || sourceIdentifier != nil || isLocalReference else { return nil }
        return Track(localID: identity, name: title, artists: artistRefs, album: album, durationMS: duration)
    }

    private var sourceIdentifier: String? {
        [id, string(metadata["songId"]), string(metadata["id"]), string(metadata["hash"]),
         string(metadata["strMediaMid"])]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && !$0.lowercased().hasPrefix("local:") }
    }

    private var rawIdentifier: String? {
        [id, string(metadata["songId"]), string(metadata["id"]), string(metadata["hash"]),
         string(metadata["strMediaMid"])]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    private var localIdentity: String {
        let sourceID = source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "unknown"
        let id = sourceIdentifier
        if sourceID == "local", let id = rawIdentifier {
            return id.lowercased().hasPrefix("local:") ? String(id.dropFirst(6)) : id
        }
        if let id { return "\(sourceID):\(id)" }
        return "\(sourceID):\(name):\(singer):\(string(metadata["albumName"]) ?? "")"
    }

    private func providerSong(title: String, album: String, coverURL: String?, duration: Int) -> ProviderSong? {
        let rawSource = source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let idString = sourceIdentifier
        let numericID = idString.flatMap(Int.init) ?? Self.stableNumericID(localIdentity)
        let artists = singer
            .components(separatedBy: CharacterSet(charactersIn: "/、,，;；&|"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " / ")
        let cover = coverURL.flatMap(URL.init(string:))
        let seconds = TimeInterval(max(0, duration)) / 1000

        switch rawSource {
        case "wy", "netease":
            guard let trackID = idString.flatMap(Int.init), trackID > 0 else { return nil }
            return ProviderSong(id: trackID, name: title, artists: artists, album: album,
                                coverURL: cover, duration: seconds, source: .netease)
        case "tx", "qq":
            let mediaMid = firstNonempty(string(metadata["strMediaMid"]))
            guard let mid = firstNonempty(id, string(metadata["songId"]), string(metadata["id"]), mediaMid) else { return nil }
            return ProviderSong(id: numericID, name: title, artists: artists, album: album,
                                coverURL: cover, duration: seconds,
                                reference: .qq(QQTrackReference(mid: mid, mediaMid: mediaMid,
                                                               albumMID: string(metadata["albumMid"]), artists: nil)))
        case "kg", "kugou":
            guard let hash = firstNonempty(string(metadata["hash"]), id, string(metadata["songId"])) else { return nil }
            return ProviderSong(id: numericID, name: title, artists: artists, album: album,
                                coverURL: cover, duration: seconds,
                                reference: .kugou(KugouTrackReference(hash: hash, albumAudioID: string(metadata["albumAudioID"]),
                                                                      mixSongID: string(metadata["mixSongID"]),
                                                                      albumID: string(metadata["albumId"]),
                                                                      qualityHashes: nil, cloud: nil)))
        case "qishui":
            guard let handle = idString else { return nil }
            return ProviderSong(id: numericID, name: title, artists: artists, album: album,
                                coverURL: cover, duration: seconds,
                                reference: .qishui(.init(trackID: handle)))
        case "bodian":
            guard let handle = idString else { return nil }
            return ProviderSong(id: numericID, name: title, artists: artists, album: album,
                                coverURL: cover, duration: seconds,
                                reference: .bodian(.init(musicID: handle)))
        default:
            guard let provider = pluginProvider(for: rawSource),
                  let idString else { return nil }
            var data: PluginData = metadata.mapValues { JSONValue.from($0) }
            data[PluginData.handleKey] = .string(idString)
            return ProviderSong(id: numericID, name: title, artists: artists, album: album,
                                coverURL: cover, duration: seconds, reference: .plugin(provider, data))
        }
    }

    private func pluginProvider(for source: String) -> MusicProvider? {
        let aliases: [String]
        switch source {
        case "bili": aliases = ["bilibili", "bili"]
        case "mg": aliases = ["migu", "mg"]
        case "kw": aliases = ["kuwo", "kw"]
        default: aliases = [source]
        }
        return aliases
            .compactMap(MusicProvider.init(rawValue:))
            .first(where: PlatformRegistry.isServed)
    }

    private static func stableNumericID(_ value: String) -> Int {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return Int(hash & 0x7fff_ffff)
    }

    private func string(_ value: Any?) -> String? {
        if let value = value as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
    }

    private func firstNonempty(_ values: String?...) -> String? {
        values.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && !$0.lowercased().hasPrefix("local:") }
    }
}

struct LXMCPlaylistContents {
    let name: String?
    let tracks: [LXMCTrackReference]
}

enum LXMCPlaylistArchiveError: LocalizedError {
    case invalidFile, unsupportedFormat(String), emptyPlaylist, tooManyTracks, fileTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidFile: "LXMC 文件无效或已损坏"
        case .unsupportedFormat(let type): "不支持的洛雪歌单格式：\(type)"
        case .emptyPlaylist: "洛雪歌单中没有可导入的歌曲"
        case .tooManyTracks: "歌单歌曲数量超出导入上限"
        case .fileTooLarge: "LXMC 文件过大"
        }
    }
}

enum LXMCPlaylistArchive {
    private static let maximumArchiveSize = 32 * 1024 * 1024
    private static let maximumJSONSize = 64 * 1024 * 1024
    private static let maximumTrackCount = 5_000

    static func decodeContents(fileAt url: URL) throws -> LXMCPlaylistContents {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        if let size, size > maximumArchiveSize { throw LXMCPlaylistArchiveError.fileTooLarge }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: maximumArchiveSize + 1) ?? Data()
        guard data.count <= maximumArchiveSize else { throw LXMCPlaylistArchiveError.fileTooLarge }
        return try decodeContents(data)
    }

    static func decode(_ data: Data) throws -> [LXMCTrackReference] {
        try decodeContents(data).tracks
    }

    static func decodeContents(_ data: Data) throws -> LXMCPlaylistContents {
        guard !data.isEmpty, data.count <= maximumArchiveSize else {
            throw data.isEmpty ? LXMCPlaylistArchiveError.invalidFile : LXMCPlaylistArchiveError.fileTooLarge
        }
        let jsonData = try unpack(data)
        guard let root = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let type = root["type"] as? String else { throw LXMCPlaylistArchiveError.invalidFile }

        let playlists: [[String: Any]]
        switch type {
        case "playListPart_v2", "playListPart", "playlist":
            guard let value = root["data"] as? [String: Any] else { throw LXMCPlaylistArchiveError.invalidFile }
            playlists = [value]
        case "playList_v2", "playList":
            guard let values = root["data"] as? [[String: Any]] else { throw LXMCPlaylistArchiveError.invalidFile }
            playlists = values
        default:
            throw LXMCPlaylistArchiveError.unsupportedFormat(type)
        }

        var name: String?
        var tracks: [LXMCTrackReference] = []
        var seenTrackCount = 0
        for playlist in playlists {
            if name == nil, let value = playlist["name"] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { name = trimmed }
            }
            guard let entries = playlist["list"] as? [[String: Any]] else {
                throw LXMCPlaylistArchiveError.invalidFile
            }
            guard entries.count <= maximumTrackCount - seenTrackCount else {
                throw LXMCPlaylistArchiveError.tooManyTracks
            }
            seenTrackCount += entries.count
            tracks.append(contentsOf: entries.compactMap { entry in
                guard let title = entry["name"] as? String,
                      !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let metadata = entry["meta"] as? [String: Any] ?? [:]
                let album = entry["album"] as? [String: Any]
                let artists = (entry["artists"] as? [[String: Any]])?
                    .compactMap { string($0["name"]) }.joined(separator: " / ")
                var preservedMetadata = metadata
                if preservedMetadata["albumName"] == nil {
                    preservedMetadata["albumName"] = string(album?["name"]) ?? ""
                }
                if preservedMetadata["picUrl"] == nil {
                    preservedMetadata["picUrl"] = string(entry["picUrl"]) ?? string(album?["picUrl"]) ?? ""
                }
                return LXMCTrackReference(
                    name: title,
                    singer: string(entry["singer"]) ?? string(entry["artist"]) ?? artists ?? "",
                    id: string(entry["id"]),
                    source: entry["source"] as? String,
                    durationMS: durationMilliseconds(entry["interval"]) ?? durationMilliseconds(entry["duration"]),
                    metadata: preservedMetadata
                )
            })
        }
        guard !tracks.isEmpty else { throw LXMCPlaylistArchiveError.emptyPlaylist }
        return LXMCPlaylistContents(name: name, tracks: tracks)
    }

    private static func string(_ value: Any?) -> String? {
        if let value = value as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
    }

    private static func durationMilliseconds(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            let raw = number.doubleValue
            let milliseconds = raw > 10_000 ? raw : raw * 1_000
            guard milliseconds.isFinite, milliseconds >= 0, milliseconds < Double(Int.max) else { return nil }
            return Int(milliseconds.rounded())
        }
        guard let raw = value as? String else { return nil }
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false)
        if (2...3).contains(parts.count), let seconds = Double(parts.last ?? "") {
            let leading = parts.dropLast().compactMap { Int($0) }
            guard leading.count == parts.count - 1, leading.allSatisfy({ $0 >= 0 }), seconds >= 0 else { return nil }
            let total = leading.reduce(0.0) { $0 * 60 + Double($1) } * 60 + seconds
            guard total.isFinite, total * 1_000 < Double(Int.max) else { return nil }
            return Int((total * 1_000).rounded())
        }
        guard let seconds = Double(raw), seconds.isFinite, seconds >= 0 else { return nil }
        let milliseconds = seconds > 10_000 ? seconds : seconds * 1_000
        guard milliseconds < Double(Int.max) else { return nil }
        return Int(milliseconds.rounded())
    }

    private static func unpack(_ data: Data) throws -> Data {
        guard data.count >= 2, data[data.startIndex] == 0x1f, data[data.startIndex + 1] == 0x8b else {
            guard data.count <= maximumJSONSize else { throw LXMCPlaylistArchiveError.fileTooLarge }
            return data
        }
        guard data.count >= 18 else { throw LXMCPlaylistArchiveError.invalidFile }
        let trailer = Array(data.suffix(4))
        let expectedSize = Int(
            UInt32(trailer[0]) | UInt32(trailer[1]) << 8 | UInt32(trailer[2]) << 16 | UInt32(trailer[3]) << 24
        )
        guard expectedSize > 0 else { throw LXMCPlaylistArchiveError.invalidFile }
        guard expectedSize <= maximumJSONSize else { throw LXMCPlaylistArchiveError.fileTooLarge }

        #if os(iOS)
        var output = Data(count: expectedSize)
        var written = 0
        let status = data.withUnsafeBytes { source in
            output.withUnsafeMutableBytes { destination in
                coda_gzip_decompress(
                    source.bindMemory(to: UInt8.self).baseAddress,
                    source.count,
                    destination.bindMemory(to: UInt8.self).baseAddress,
                    destination.count,
                    &written
                )
            }
        }
        guard status == 0, written == expectedSize else { throw LXMCPlaylistArchiveError.invalidFile }
        return output
        #else
        throw LXMCPlaylistArchiveError.invalidFile
        #endif
    }
}

struct LXMCImportSummary {
    let imported: Int
    let localOnly: Int
    let skippedIncomplete: Int
}

enum LXMCPlaylistImporter {
    @MainActor
    static func addToLocalFavorites(
        _ references: [LXMCTrackReference],
        store: LocalTrackFavoritesStore,
        progress: @escaping @MainActor (Int, Int) -> Void
    ) throws -> LXMCImportSummary {
        var tracks: [Track] = []
        for (index, reference) in references.enumerated() {
            if let track = reference.localFavoriteTrack { tracks.append(track) }
            progress(index + 1, references.count)
        }
        guard !tracks.isEmpty else { throw LXMCPlaylistArchiveError.emptyPlaylist }
        try store.add(contentsOf: tracks)
        return LXMCImportSummary(
            imported: tracks.count,
            localOnly: tracks.filter(\.isLocalOnly).count,
            skippedIncomplete: references.count - tracks.count
        )
    }
}

extension UTType {
    static var lxmc: UTType { UTType(filenameExtension: "lxmc", conformingTo: .data) ?? .data }
}
