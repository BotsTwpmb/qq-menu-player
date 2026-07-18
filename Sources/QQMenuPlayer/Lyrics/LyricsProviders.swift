import Foundation

public protocol LyricsHTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionLyricsHTTPClient: LyricsHTTPClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LyricsError.network
        }
        return (data, httpResponse)
    }
}

public struct LRCLIBLyricsProvider: LyricsProvider {
    private let client: any LyricsHTTPClient

    public init(client: any LyricsHTTPClient) {
        self.client = client
    }

    public func fetchLyrics(for song: NowPlayingSnapshot) async throws -> String {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: song.title),
            URLQueryItem(name: "artist_name", value: song.artist),
            URLQueryItem(name: "album_name", value: song.album),
            URLQueryItem(name: "duration", value: String(Int(song.duration.rounded())))
        ]
        guard let url = components?.url else { throw LyricsError.notFound }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.setValue("QQMenuPlayer/0.1", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await client.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            throw response.statusCode == 404 ? LyricsError.notFound : LyricsError.network
        }
        guard let payload = try? JSONDecoder().decode(LRCLIBResponse.self, from: data) else {
            throw LyricsError.malformed
        }
        guard let lyrics = payload.syncedLyrics,
              !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LyricsError.notFound
        }
        return lyrics
    }
}

private struct LRCLIBResponse: Decodable {
    let syncedLyrics: String?
}

public struct QQMusicLyricsProvider: LyricsProvider {
    private let client: any LyricsHTTPClient

    public init(client: any LyricsHTTPClient) {
        self.client = client
    }

    public func fetchLyrics(for song: NowPlayingSnapshot) async throws -> String {
        let songMid = try await resolveSongMid(for: song)
        var components = URLComponents(
            string: "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg"
        )
        components?.queryItems = [
            URLQueryItem(name: "songmid", value: songMid),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "nobase64", value: "0")
        ]
        guard let url = components?.url else { throw LyricsError.notFound }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue("QQMenuPlayer/0.1", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await client.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            throw LyricsError.network
        }
        guard let payload = try? JSONDecoder().decode(QQLyricsResponse.self, from: data),
              let decoded = Data(base64Encoded: payload.lyric),
              let lyrics = String(data: decoded, encoding: .utf8) else {
            throw LyricsError.malformed
        }
        guard !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LyricsError.notFound
        }
        return lyrics
    }

    private func resolveSongMid(for song: NowPlayingSnapshot) async throws -> String {
        var components = URLComponents(
            string: "https://c.y.qq.com/soso/fcgi-bin/client_search_cp"
        )
        components?.queryItems = [
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "p", value: "1"),
            URLQueryItem(name: "n", value: "10"),
            URLQueryItem(name: "w", value: "\(song.title) \(song.artist)")
        ]
        guard let url = components?.url else { throw LyricsError.notFound }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue("QQMenuPlayer/0.1", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await client.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            throw LyricsError.network
        }
        guard let payload = try? JSONDecoder().decode(QQSearchResponse.self, from: data) else {
            throw LyricsError.malformed
        }

        let matches = payload.data.song.list.filter { candidate in
            normalize(candidate.songName) == normalize(song.title)
                && artistMatches(candidate.singers.map(\.name), songArtist: song.artist)
                && (song.duration <= 0 || abs(Double(candidate.interval) - song.duration) <= 5)
        }
        if !song.album.isEmpty {
            let albumMatches = matches.filter {
                normalize($0.albumName) == normalize(song.album)
            }
            if albumMatches.count == 1 {
                return albumMatches[0].songMid
            }
        }
        guard matches.count == 1 else { throw LyricsError.notFound }
        return matches[0].songMid
    }

    private func artistMatches(_ singers: [String], songArtist: String) -> Bool {
        let normalizedSingers = Set(singers.map(normalize))
        let normalizedArtist = normalize(songArtist)
        if normalizedSingers.contains(normalizedArtist) { return true }

        let separators = CharacterSet(charactersIn: "/、,&，")
        let expandedArtist = songArtist
            .replacingOccurrences(of: " feat. ", with: ",", options: .caseInsensitive)
            .replacingOccurrences(of: " ft. ", with: ",", options: .caseInsensitive)
        let artistParts = expandedArtist
            .components(separatedBy: separators)
            .map(normalize)
            .filter { !$0.isEmpty }
        return artistParts.contains { normalizedSingers.contains($0) }
    }

    private func normalize(_ value: String) -> String {
        value.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "zh_Hans_CN")
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct QQLyricsResponse: Decodable {
    let lyric: String
}

private struct QQSearchResponse: Decodable {
    struct DataPayload: Decodable {
        struct SongPayload: Decodable {
            let list: [Song]
        }
        let song: SongPayload
    }

    struct Song: Decodable {
        struct Singer: Decodable {
            let name: String
        }

        let songMid: String
        let songName: String
        let singers: [Singer]
        let albumName: String
        let interval: Int

        enum CodingKeys: String, CodingKey {
            case songMid = "songmid"
            case songName = "songname"
            case singers = "singer"
            case albumName = "albumname"
            case interval
        }
    }

    let data: DataPayload
}
