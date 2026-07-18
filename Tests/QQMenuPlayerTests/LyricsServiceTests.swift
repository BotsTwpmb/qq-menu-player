import Foundation
import Testing
@testable import QQMenuPlayer

@Suite("Lyrics parsing and lookup")
struct LyricsServiceTests {
    @Test("Parses multiple LRC timestamps and selects the current line")
    func parsesMultipleLrcTimestamps() throws {
        let document = try LRCParser.parse(
            "[00:10.00][00:12.50]风吹过来\n[00:20.00]下一句"
        )

        #expect(document.lines.count == 3)
        #expect(document.currentLine(at: 12.6)?.text == "风吹过来")
        #expect(document.currentLine(at: 19.9)?.text == "风吹过来")
        #expect(document.currentLine(at: 20)?.text == "下一句")
    }

    @Test("Parses QRC millisecond line timestamps")
    func parsesQrcLineTimestamps() throws {
        let document = try LRCParser.parse(
            "[10500,2100]第一句(10500,500)\n[12600,2000]第二句(12600,500)"
        )

        #expect(document.lines.map(\.time) == [10.5, 12.6])
        #expect(document.currentLine(at: 12.59)?.text == "第一句")
        #expect(document.currentLine(at: 12.6)?.text == "第二句")
    }

    @Test("Returns previous, current and next lyric lines")
    func returnsThreeLineWindow() throws {
        let document = try LRCParser.parse(
            "[00:01.00]上一句\n[00:02.00]当前句\n[00:03.00]下一句"
        )

        let window = document.window(at: 2.5)

        #expect(window.previous?.text == "上一句")
        #expect(window.current?.text == "当前句")
        #expect(window.next?.text == "下一句")
    }

    @Test("Falls back to the second provider and caches a successful result")
    func fallsBackAndCaches() async throws {
        let first = RecordingLyricsProvider(
            result: .failure(.notFound)
        )
        let second = RecordingLyricsProvider(
            result: .success("[00:01.00]hello")
        )
        let cache = MemoryLyricsCache()
        let service = LyricsService(
            providers: [first, second],
            cache: cache
        )
        let song = fixtureSong()

        let firstLookup = try await service.lyrics(for: song)
        let cachedLookup = try await service.lyrics(for: song)

        #expect(firstLookup.currentLine(at: 1)?.text == "hello")
        #expect(cachedLookup == firstLookup)
        #expect(await first.callCount == 1)
        #expect(await second.callCount == 1)
    }

    @Test("Returns not found only after every provider fails")
    func allProvidersFail() async {
        let service = LyricsService(
            providers: [
                RecordingLyricsProvider(result: .failure(.notFound)),
                RecordingLyricsProvider(result: .failure(.network))
            ],
            cache: MemoryLyricsCache(),
            maximumAttempts: 1
        )

        await #expect(throws: LyricsError.notFound) {
            try await service.lyrics(for: fixtureSong())
        }
    }

    @Test("Retries a transient lyrics failure for the current song")
    func retriesTransientFailure() async throws {
        let provider = SequencedLyricsProvider(results: [
            .failure(.network),
            .success("[00:01.00]recovered")
        ])
        let service = LyricsService(
            providers: [provider],
            cache: MemoryLyricsCache(),
            maximumAttempts: 2,
            retryDelay: .zero
        )

        let lyrics = try await service.lyrics(for: fixtureSong())

        #expect(lyrics.currentLine(at: 1)?.text == "recovered")
        #expect(await provider.callCount == 2)
    }

    @Test("LRCLIB provider requests song identity and returns synchronized lyrics")
    func lrclibProviderDecodesSynchronizedLyrics() async throws {
        let client = ScriptedHTTPClient(responses: [
            .init(
                path: "/api/get",
                statusCode: 200,
                body: #"{"syncedLyrics":"[00:01.00]hello"}"#
            )
        ])
        let provider = LRCLIBLyricsProvider(client: client)

        let lyrics = try await provider.fetchLyrics(for: fixtureSong())
        let requests = await client.requests

        #expect(lyrics == "[00:01.00]hello")
        #expect(requests.count == 1)
        #expect(requests[0].url?.host == "lrclib.net")
        #expect(requests[0].url?.query?.contains("track_name=Song") == true)
        #expect(requests[0].url?.query?.contains("duration=180") == true)
    }

    @Test("QQ Music provider resolves songmid before requesting Base64 lyrics")
    func qqMusicProviderResolvesSongMid() async throws {
        let encodedLyrics = Data("[00:01.00]你好".utf8).base64EncodedString()
        let client = ScriptedHTTPClient(responses: [
            .init(
                path: "/soso/fcgi-bin/client_search_cp",
                statusCode: 200,
                body: #"{"data":{"song":{"list":[{"songmid":"mid-123","songname":"Song","singer":[{"name":"Artist"}],"albumname":"Album","interval":180}]}}}"#
            ),
            .init(
                path: "/lyric/fcgi-bin/fcg_query_lyric_new.fcg",
                statusCode: 200,
                body: #"{"lyric":"\#(encodedLyrics)"}"#
            )
        ])
        let provider = QQMusicLyricsProvider(client: client)

        let lyrics = try await provider.fetchLyrics(for: fixtureSong())
        let requests = await client.requests

        #expect(lyrics == "[00:01.00]你好")
        #expect(requests.count == 2)
        #expect(requests[1].url?.query?.contains("songmid=mid-123") == true)
        #expect(requests[1].value(forHTTPHeaderField: "Referer") == "https://y.qq.com/")
    }

    @Test("QQ Music accepts split artists and a unique album mismatch")
    func qqMusicProviderToleratesMetadataDifferences() async throws {
        let encodedLyrics = Data("[00:01.00]你好".utf8).base64EncodedString()
        let client = ScriptedHTTPClient(responses: [
            .init(
                path: "/soso/fcgi-bin/client_search_cp",
                statusCode: 200,
                body: #"{"data":{"song":{"list":[{"songmid":"mid-456","songname":"Song","singer":[{"name":"Artist"},{"name":"Guest"}],"albumname":"Catalog Album","interval":180}]}}}"#
            ),
            .init(
                path: "/lyric/fcgi-bin/fcg_query_lyric_new.fcg",
                statusCode: 200,
                body: #"{"lyric":"\#(encodedLyrics)"}"#
            )
        ])
        let provider = QQMusicLyricsProvider(client: client)
        let song = NowPlayingSnapshot(
            bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
            playbackState: .playing,
            title: "Song",
            artist: "Artist / Guest",
            album: "Media Album",
            duration: 180
        )

        let lyrics = try await provider.fetchLyrics(for: song)

        #expect(lyrics == "[00:01.00]你好")
    }

    @Test("Disk cache survives a new cache instance")
    func diskCachePersistsLyrics() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = FileLyricsCache(directoryURL: directory)

        await first.insert("[00:01.00]cached", for: "song|artist|180")
        let second = FileLyricsCache(directoryURL: directory)

        #expect(await second.value(for: "song|artist|180") == "[00:01.00]cached")
    }

    private func fixtureSong() -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
            playbackState: .playing,
            title: "Song",
            artist: "Artist",
            album: "Album",
            duration: 180
        )
    }
}

private struct HTTPFixture: Sendable {
    let path: String
    let statusCode: Int
    let body: String
}

private actor ScriptedHTTPClient: LyricsHTTPClient {
    private var responses: [HTTPFixture]
    private(set) var requests: [URLRequest] = []

    init(responses: [HTTPFixture]) {
        self.responses = responses
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        guard !responses.isEmpty else { throw LyricsError.network }
        let response = responses.removeFirst()
        guard request.url?.path == response.path,
              let url = request.url,
              let httpResponse = HTTPURLResponse(
                url: url,
                statusCode: response.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
              ) else {
            throw LyricsError.network
        }
        return (Data(response.body.utf8), httpResponse)
    }
}

private actor RecordingLyricsProvider: LyricsProvider {
    private let result: Result<String, LyricsError>
    private(set) var callCount = 0

    init(result: Result<String, LyricsError>) {
        self.result = result
    }

    func fetchLyrics(for song: NowPlayingSnapshot) async throws -> String {
        callCount += 1
        return try result.get()
    }
}

private actor SequencedLyricsProvider: LyricsProvider {
    private var results: [Result<String, LyricsError>]
    private(set) var callCount = 0

    init(results: [Result<String, LyricsError>]) {
        self.results = results
    }

    func fetchLyrics(for song: NowPlayingSnapshot) async throws -> String {
        callCount += 1
        guard !results.isEmpty else { throw LyricsError.notFound }
        return try results.removeFirst().get()
    }
}
