import Foundation

public enum LyricsError: Error, Sendable, Equatable {
    case notFound
    case malformed
    case network
}

public struct LyricLine: Sendable, Equatable {
    public let time: TimeInterval
    public let text: String

    public init(time: TimeInterval, text: String) {
        self.time = time
        self.text = text
    }
}

public struct LyricWindow: Sendable, Equatable {
    public let previous: LyricLine?
    public let current: LyricLine?
    public let next: LyricLine?
}

public struct LyricsDocument: Sendable, Equatable {
    public let lines: [LyricLine]
    public let offset: TimeInterval

    public init(lines: [LyricLine], offset: TimeInterval = 0) {
        self.lines = lines
        self.offset = offset
    }

    public func currentLine(at elapsedTime: TimeInterval) -> LyricLine? {
        let adjustedTime = elapsedTime + offset
        return lines.last { $0.time <= adjustedTime }
    }

    public func window(at elapsedTime: TimeInterval) -> LyricWindow {
        guard let currentIndex = lines.lastIndex(where: {
            $0.time <= elapsedTime + offset
        }) else {
            return LyricWindow(
                previous: nil,
                current: nil,
                next: lines.first
            )
        }

        return LyricWindow(
            previous: currentIndex > 0 ? lines[currentIndex - 1] : nil,
            current: lines[currentIndex],
            next: currentIndex + 1 < lines.count ? lines[currentIndex + 1] : nil
        )
    }
}

public enum LRCParser {
    private static let lrcExpression = try! NSRegularExpression(
        pattern: #"\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\]"#
    )
    private static let qrcExpression = try! NSRegularExpression(
        pattern: #"^\[(\d+),(\d+)\](.*)$"#
    )
    private static let qrcWordExpression = try! NSRegularExpression(
        pattern: #"\(\d+,\d+\)"#
    )

    public static func parse(
        _ rawLyrics: String,
        offset: TimeInterval = 0
    ) throws -> LyricsDocument {
        var parsed: [(line: LyricLine, order: Int)] = []
        var order = 0

        for rawLine in rawLyrics.components(separatedBy: .newlines) {
            let range = NSRange(rawLine.startIndex..., in: rawLine)

            if let match = qrcExpression.firstMatch(
                in: rawLine,
                range: range
            ),
               let startRange = Range(match.range(at: 1), in: rawLine),
               let textRange = Range(match.range(at: 3), in: rawLine),
               let milliseconds = Double(rawLine[startRange]) {
                let text = removeQRCWordTiming(String(rawLine[textRange]))
                append(
                    time: milliseconds / 1_000,
                    text: text,
                    order: &order,
                    to: &parsed
                )
                continue
            }

            let matches = lrcExpression.matches(in: rawLine, range: range)
            guard !matches.isEmpty else { continue }

            let textStart = matches.map(\.range.upperBound).max() ?? range.location
            let textRange = NSRange(
                location: textStart,
                length: range.upperBound - textStart
            )
            guard let swiftTextRange = Range(textRange, in: rawLine) else { continue }
            let text = String(rawLine[swiftTextRange]).trimmingCharacters(in: .whitespaces)

            for match in matches {
                guard let minuteRange = Range(match.range(at: 1), in: rawLine),
                      let secondRange = Range(match.range(at: 2), in: rawLine),
                      let minutes = Double(rawLine[minuteRange]),
                      let seconds = Double(rawLine[secondRange]) else {
                    continue
                }
                let fraction: Double
                if let fractionRange = Range(match.range(at: 3), in: rawLine) {
                    fraction = Double("0.\(rawLine[fractionRange])") ?? 0
                } else {
                    fraction = 0
                }
                append(
                    time: minutes * 60 + seconds + fraction,
                    text: text,
                    order: &order,
                    to: &parsed
                )
            }
        }

        guard !parsed.isEmpty else { throw LyricsError.malformed }
        let sortedLines = parsed.sorted {
            $0.line.time == $1.line.time
                ? $0.order < $1.order
                : $0.line.time < $1.line.time
        }.map(\.line)
        return LyricsDocument(lines: sortedLines, offset: offset)
    }

    private static func append(
        time: TimeInterval,
        text: String,
        order: inout Int,
        to parsed: inout [(line: LyricLine, order: Int)]
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        parsed.append((LyricLine(time: time, text: trimmed), order))
        order += 1
    }

    private static func removeQRCWordTiming(_ text: String) -> String {
        qrcWordExpression.stringByReplacingMatches(
            in: text,
            range: NSRange(text.startIndex..., in: text),
            withTemplate: ""
        )
    }
}

public protocol LyricsProvider: Sendable {
    func fetchLyrics(for song: NowPlayingSnapshot) async throws -> String
}

public protocol LyricsLookingUp: Sendable {
    func lyrics(for song: NowPlayingSnapshot) async throws -> LyricsDocument
}

public protocol LyricsCaching: Sendable {
    func value(for key: String) async -> String?
    func insert(_ lyrics: String, for key: String) async
}

public actor MemoryLyricsCache: LyricsCaching {
    private var storage: [String: String] = [:]

    public init() {}

    public func value(for key: String) -> String? {
        storage[key]
    }

    public func insert(_ lyrics: String, for key: String) {
        storage[key] = lyrics
    }
}

public actor FileLyricsCache: LyricsCaching {
    private let directoryURL: URL
    private let fileManager: FileManager

    public init(
        directoryURL: URL,
        fileManager: FileManager = .default
    ) {
        self.directoryURL = directoryURL
        self.fileManager = fileManager
    }

    public func value(for key: String) -> String? {
        try? String(contentsOf: fileURL(for: key), encoding: .utf8)
    }

    public func insert(_ lyrics: String, for key: String) {
        do {
            try fileManager.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
            try lyrics.write(
                to: fileURL(for: key),
                atomically: true,
                encoding: .utf8
            )
        } catch {
            return
        }
    }

    private func fileURL(for key: String) -> URL {
        let fileName = Data(key.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return directoryURL.appending(path: "\(fileName).lrc")
    }
}

public actor LyricsService: LyricsLookingUp {
    private let providers: [any LyricsProvider]
    private let cache: any LyricsCaching
    private let maximumAttempts: Int
    private let retryDelay: Duration

    public init(
        providers: [any LyricsProvider],
        cache: any LyricsCaching,
        maximumAttempts: Int = 3,
        retryDelay: Duration = .seconds(1)
    ) {
        self.providers = providers
        self.cache = cache
        self.maximumAttempts = max(1, maximumAttempts)
        self.retryDelay = retryDelay
    }

    public func lyrics(for song: NowPlayingSnapshot) async throws -> LyricsDocument {
        let key = cacheKey(for: song)
        if let cached = await cache.value(for: key),
           let document = try? LRCParser.parse(cached) {
            return document
        }

        for attempt in 0..<maximumAttempts {
            var encounteredRetryableFailure = false

            for provider in providers {
                try Task.checkCancellation()
                do {
                    let rawLyrics = try await provider.fetchLyrics(for: song)
                    let document = try LRCParser.parse(rawLyrics)
                    try Task.checkCancellation()
                    await cache.insert(rawLyrics, for: key)
                    return document
                } catch is CancellationError {
                    throw CancellationError()
                } catch LyricsError.network {
                    encounteredRetryableFailure = true
                } catch is URLError {
                    encounteredRetryableFailure = true
                } catch {
                    continue
                }
            }

            guard encounteredRetryableFailure,
                  attempt + 1 < maximumAttempts else {
                break
            }
            try await Task.sleep(for: retryDelay)
        }

        throw LyricsError.notFound
    }

    private func cacheKey(for song: NowPlayingSnapshot) -> String {
        [
            song.title,
            song.artist,
            song.album,
            String(Int(song.duration.rounded()))
        ]
        .map {
            $0.folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "zh_Hans_CN")
            ).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .joined(separator: "|")
    }
}
