import Foundation
import SQLite3

public protocol FavoriteLookingUp: Sendable {
    func status(for song: NowPlayingSnapshot) -> FavoriteStatus
}

public struct QQMusicFavoriteStore: FavoriteLookingUp, Sendable {
    public static let defaultDatabaseURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Containers/com.tencent.QQMusicMac/Data/Library/Application Support/QQMusicMac/qqmusic.sqlite")

    private let databaseURL: URL

    public init(databaseURL: URL = Self.defaultDatabaseURL) {
        self.databaseURL = databaseURL
    }

    public func status(for song: NowPlayingSnapshot) -> FavoriteStatus {
        guard FileManager.default.fileExists(atPath: databaseURL.path) else {
            return .unknown
        }

        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(databaseURL.path, &database, flags, nil) == SQLITE_OK,
              let database else {
            sqlite3_close(database)
            return .unknown
        }
        defer { sqlite3_close(database) }

        sqlite3_busy_timeout(database, 50)
        guard sqlite3_exec(database, "PRAGMA query_only=ON", nil, nil, nil) == SQLITE_OK else {
            return .unknown
        }

        if let identifier = exactNumericIdentifier(for: song) {
            return exactStatus(identifier: identifier, database: database)
        }
        return metadataStatus(for: song, database: database)
    }

    private func exactNumericIdentifier(for song: NowPlayingSnapshot) -> Int64? {
        [song.contentItemIdentifier, song.uniqueIdentifier]
            .compactMap { $0 }
            .first { !$0.isEmpty }
            .flatMap(Int64.init)
    }

    private func exactStatus(
        identifier: Int64,
        database: OpaquePointer
    ) -> FavoriteStatus {
        let sql = """
        SELECT 1
        FROM NEWFOLDERS AS f
        JOIN NEWFOLDERSONGS AS fs ON fs.seq = f.seq
        JOIN SONGS AS s ON s.id = fs.id AND s.type = fs.type
        WHERE f.folderid = 201 AND s.id = ?
        LIMIT 1
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            sqlite3_finalize(statement)
            return .unknown
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_bind_int64(statement, 1, identifier) == SQLITE_OK else {
            return .unknown
        }

        switch sqlite3_step(statement) {
        case SQLITE_ROW:
            return .liked
        case SQLITE_DONE:
            return .notLiked
        default:
            return .unknown
        }
    }

    private func metadataStatus(
        for song: NowPlayingSnapshot,
        database: OpaquePointer
    ) -> FavoriteStatus {
        let sql = """
        SELECT s.name, s.singer, s.album
        FROM NEWFOLDERS AS f
        JOIN NEWFOLDERSONGS AS fs ON fs.seq = f.seq
        JOIN SONGS AS s ON s.id = fs.id AND s.type = fs.type
        WHERE f.folderid = 201
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            sqlite3_finalize(statement)
            return .unknown
        }
        defer { sqlite3_finalize(statement) }

        var candidates: [FavoriteCandidate] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let title = string(at: 0, statement: statement),
                      let artist = string(at: 1, statement: statement),
                      let album = string(at: 2, statement: statement) else {
                    return .unknown
                }
                if normalize(title) == normalize(song.title),
                   artistMatches(snapshotArtist: song.artist, databaseArtist: artist) {
                    candidates.append(FavoriteCandidate(album: album))
                }
            case SQLITE_DONE:
                if candidates.isEmpty { return .notLiked }
                if candidates.count == 1 { return .liked }
                guard !song.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return .unknown
                }
                let albumMatches = candidates.filter {
                    normalize($0.album) == normalize(song.album)
                }
                return albumMatches.count == 1 ? .liked : .unknown
            default:
                return .unknown
            }
        }
    }

    private func string(
        at column: Int32,
        statement: OpaquePointer
    ) -> String? {
        guard let value = sqlite3_column_text(statement, column) else {
            return nil
        }
        return String(cString: value)
    }

    private func normalize(_ value: String) -> String {
        value.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "zh_Hans_CN")
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func artistMatches(
        snapshotArtist: String,
        databaseArtist: String
    ) -> Bool {
        let snapshot = normalize(snapshotArtist)
        let database = normalize(databaseArtist)
        if snapshot == database { return true }

        let separators = CharacterSet.newlines.union(
            CharacterSet(charactersIn: "/,、;；")
        )
        let snapshotArtists = Set(
            snapshotArtist
                .components(separatedBy: separators)
                .map(normalize)
                .filter { !$0.isEmpty }
        )
        let databaseArtists = Set(
            databaseArtist
                .components(separatedBy: separators)
                .map(normalize)
                .filter { !$0.isEmpty }
        )
        return !snapshotArtists.isEmpty
            && snapshotArtists.isSubset(of: databaseArtists)
    }
}

private struct FavoriteCandidate {
    let album: String
}
