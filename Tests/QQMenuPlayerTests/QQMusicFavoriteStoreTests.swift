import Foundation
import Testing
@testable import QQMenuPlayer

@Suite("QQ Music favorite lookup")
struct QQMusicFavoriteStoreTests {
    @Test("Exact numeric media identifier returns liked")
    func exactIdentifierMatch() throws {
        let fixture = try FavoriteFixture(songs: [
            .init(id: 123, title: "起风了", artist: "买辣椒也用券", album: "起风了", liked: true)
        ])
        defer { fixture.remove() }
        let store = QQMusicFavoriteStore(databaseURL: fixture.databaseURL)

        let status = store.status(for: fixture.snapshot(identifier: "123"))

        #expect(status == .liked)
    }

    @Test("Exact numeric media identifier absent from liked folder returns not liked")
    func exactIdentifierNotLiked() throws {
        let fixture = try FavoriteFixture(songs: [
            .init(id: 456, title: "未收藏", artist: "歌手", album: "专辑", liked: false)
        ])
        defer { fixture.remove() }
        let store = QQMusicFavoriteStore(databaseURL: fixture.databaseURL)

        let status = store.status(for: fixture.snapshot(identifier: "456"))

        #expect(status == .notLiked)
    }

    @Test("Unique normalized metadata fallback returns liked")
    func uniqueMetadataFallback() throws {
        let fixture = try FavoriteFixture(songs: [
            .init(id: 789, title: "Hello", artist: "Luna", album: "Golden Hour", liked: true)
        ])
        defer { fixture.remove() }
        let store = QQMusicFavoriteStore(databaseURL: fixture.databaseURL)
        let song = fixture.snapshot(
            identifier: nil,
            title: "  hello  ",
            artist: "luna",
            album: "golden hour"
        )

        #expect(store.status(for: song) == .liked)
    }

    @Test("MediaRemote primary artist matches a QQ Music multi-artist entry")
    func primaryArtistMatchesMultiArtistEntry() throws {
        let fixture = try FavoriteFixture(songs: [
            .init(
                id: 790,
                title: "Floating(feat. Khalid) (filous Remix)",
                artist: "Alina Baraz\nfilous\nKhalid",
                album: "Floating (feat. Khalid) [filous Remix]",
                liked: true
            )
        ])
        defer { fixture.remove() }
        let store = QQMusicFavoriteStore(databaseURL: fixture.databaseURL)
        let song = fixture.snapshot(
            identifier: nil,
            title: "Floating(feat. Khalid) (filous Remix)",
            artist: "Alina Baraz",
            album: "Floating (feat. Khalid) [filous Remix]"
        )

        #expect(store.status(for: song) == .liked)
    }

    @Test("Ambiguous metadata fallback returns unknown")
    func ambiguousMetadataFallback() throws {
        let fixture = try FavoriteFixture(songs: [
            .init(id: 1, title: "Same", artist: "Singer", album: "A", liked: true),
            .init(id: 2, title: "Same", artist: "Singer", album: "A", liked: true)
        ])
        defer { fixture.remove() }
        let store = QQMusicFavoriteStore(databaseURL: fixture.databaseURL)

        #expect(store.status(for: fixture.snapshot(identifier: nil, title: "Same", artist: "Singer", album: "A")) == .unknown)
    }

    @Test("Missing database and changed schema return unknown")
    func unreadableDatabaseReturnsUnknown() throws {
        let missingURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
        let missing = QQMusicFavoriteStore(databaseURL: missingURL)
        #expect(missing.status(for: FavoriteFixture.defaultSnapshot) == .unknown)

        let malformedURL = FileManager.default.temporaryDirectory
            .appending(path: "\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: malformedURL) }
        try runSQLite(at: malformedURL, sql: "CREATE TABLE unrelated(value TEXT);")
        let malformed = QQMusicFavoriteStore(databaseURL: malformedURL)
        #expect(malformed.status(for: FavoriteFixture.defaultSnapshot) == .unknown)
    }
}

private struct FavoriteSongFixture {
    let id: Int64
    let title: String
    let artist: String
    let album: String
    let liked: Bool
}

private final class FavoriteFixture {
    static let defaultSnapshot = NowPlayingSnapshot(
        bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
        playbackState: .playing,
        title: "起风了",
        artist: "买辣椒也用券",
        album: "起风了"
    )

    let directoryURL: URL
    let databaseURL: URL

    init(songs: [FavoriteSongFixture]) throws {
        directoryURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        databaseURL = directoryURL.appending(path: "qqmusic.sqlite")
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )

        var statements = [
            "CREATE TABLE NEWFOLDERS (seq INTEGER PRIMARY KEY, folderid INTEGER, folderName TEXT);",
            "CREATE TABLE NEWFOLDERSONGS (seq INTEGER, id INTEGER, type INTEGER, PRIMARY KEY(seq,id,type));",
            "CREATE TABLE SONGS (id INTEGER, type INTEGER, name TEXT, singer TEXT, album TEXT, PRIMARY KEY(id,type));",
            "INSERT INTO NEWFOLDERS(seq,folderid,folderName) VALUES(1,201,'我喜欢');"
        ]
        for song in songs {
            statements.append(
                "INSERT INTO SONGS(id,type,name,singer,album) VALUES(\(song.id),0,'\(sql(song.title))','\(sql(song.artist))','\(sql(song.album))');"
            )
            if song.liked {
                statements.append(
                    "INSERT INTO NEWFOLDERSONGS(seq,id,type) VALUES(1,\(song.id),0);"
                )
            }
        }
        try runSQLite(at: databaseURL, sql: statements.joined())
    }

    func snapshot(
        identifier: String?,
        title: String = "起风了",
        artist: String = "买辣椒也用券",
        album: String = "起风了"
    ) -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
            playbackState: .playing,
            title: title,
            artist: artist,
            album: album,
            contentItemIdentifier: identifier
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: directoryURL)
    }
}

private func sql(_ value: String) -> String {
    value.replacingOccurrences(of: "'", with: "''")
}

private func runSQLite(at url: URL, sql: String) throws {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/sqlite3")
    process.arguments = [url.path, sql]
    let errorPipe = Pipe()
    process.standardError = errorPipe
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        let error = String(
            data: errorPipe.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? "sqlite fixture failed"
        throw NSError(domain: "FavoriteFixture", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: error])
    }
}
