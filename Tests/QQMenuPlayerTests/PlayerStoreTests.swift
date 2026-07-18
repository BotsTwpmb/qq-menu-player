import Foundation
import Testing
@testable import QQMenuPlayer

@Suite("Player store orchestration", .serialized)
@MainActor
struct PlayerStoreTests {
    @Test("Late enrichment from the previous song is discarded")
    func discardsLateEnrichment() async throws {
        let lyrics = DelayedLyricsLookup(delays: ["A": 80, "B": 5])
        let store = PlayerStore(
            media: RecordingMediaController(),
            lyrics: lyrics,
            favorites: FavoriteLookupStub(statuses: ["A": .liked, "B": .notLiked])
        )

        store.apply(snapshot: song(title: "A"), now: 100)
        store.apply(snapshot: song(title: "B"), now: 101)
        try await Task.sleep(for: .milliseconds(120))

        #expect(store.snapshot?.title == "B")
        #expect(store.lyrics?.currentLine(at: 1)?.text == "B lyric")
        #expect(store.favoriteStatus == .notLiked)
    }

    @Test("Playing progress interpolates from remote timestamp and clamps to duration")
    func progressInterpolationClamps() {
        let store = makeStore()
        store.apply(
            snapshot: song(
                title: "Progress",
                duration: 23,
                elapsed: 20,
                timestamp: 1_000
            ),
            now: 1_000
        )

        #expect(store.displayElapsed(at: 1_002) == 22)
        #expect(store.displayElapsed(at: 1_010) == 23)
    }

    @Test("Presentation clock advances synchronized lyrics without a media event")
    func presentationClockAdvancesLyrics() async throws {
        let store = PlayerStore(
            media: RecordingMediaController(),
            lyrics: FixedLyricsLookup(document: LyricsDocument(lines: [
                LyricLine(time: 0, text: "First"),
                LyricLine(time: 2, text: "Second")
            ])),
            favorites: FavoriteLookupStub(statuses: [:])
        )
        store.apply(
            snapshot: song(title: "Lyrics", elapsed: 0, timestamp: 1_000),
            now: 1_000
        )
        try await Task.sleep(for: .milliseconds(10))

        store.advanceTime(to: 1_002.1)

        #expect(store.presentationTime == 1_002.1)
        #expect(store.lyricWindow(at: store.presentationTime).current?.text == "Second")
        #expect(store.lyricsLoadState == .available)
    }

    @Test("Lyrics loading and unavailable states are distinguishable")
    func exposesLyricsLoadingState() async throws {
        let store = PlayerStore(
            media: RecordingMediaController(),
            lyrics: FailingLyricsLookup(),
            favorites: FavoriteLookupStub(statuses: [:])
        )

        store.apply(snapshot: song(title: "Missing"), now: 100)
        #expect(store.lyricsLoadState == .loading)

        try await Task.sleep(for: .milliseconds(10))
        #expect(store.lyricsLoadState == .unavailable)
    }

    @Test("Non-QQ media collapses and clears song enrichment")
    func nonQQMediaCollapses() async throws {
        let store = makeStore()
        store.apply(snapshot: song(title: "QQ"), now: 100)
        store.apply(
            snapshot: NowPlayingSnapshot(
                bundleIdentifier: "com.apple.Music",
                playbackState: .playing,
                title: "Other"
            ),
            now: 101
        )
        try await Task.sleep(for: .milliseconds(10))

        #expect(store.snapshot == nil)
        #expect(store.favoriteStatus == .unknown)
        #expect(store.menuBarState.presentation == .compactIdle)
    }

    @Test("Controls are forwarded without optimistic playback mutation")
    func forwardsControls() async throws {
        let media = RecordingMediaController()
        let store = PlayerStore(
            media: media,
            lyrics: DelayedLyricsLookup(delays: [:]),
            favorites: FavoriteLookupStub(statuses: [:])
        )
        store.apply(snapshot: song(title: "Song"), now: 100)

        try await store.send(.togglePlayPause)

        #expect(media.commands == [.togglePlayPause])
        #expect(store.snapshot?.playbackState == .playing)
    }

    @Test("Seeking clamps to the song duration and forwards the position")
    func forwardsClampedSeek() async throws {
        let media = RecordingMediaController()
        let store = PlayerStore(
            media: media,
            lyrics: DelayedLyricsLookup(delays: [:]),
            favorites: FavoriteLookupStub(statuses: [:])
        )
        store.apply(snapshot: song(title: "Song", duration: 180), now: 100)

        try await store.seek(to: 250)
        try await store.seek(to: -10)

        #expect(media.seekPositions == [180, 0])
    }

    @Test("Stopping the store cancels the active media stream")
    func stopCancelsMediaStream() async throws {
        let media = CancellableMediaController()
        let store = PlayerStore(
            media: media,
            lyrics: DelayedLyricsLookup(delays: [:]),
            favorites: FavoriteLookupStub(statuses: [:])
        )
        store.start()
        try await Task.sleep(for: .milliseconds(10))

        store.stop()
        try await Task.sleep(for: .milliseconds(10))

        #expect(media.wasTerminated)
    }

    private func makeStore() -> PlayerStore {
        PlayerStore(
            media: RecordingMediaController(),
            lyrics: DelayedLyricsLookup(delays: [:]),
            favorites: FavoriteLookupStub(statuses: [:])
        )
    }

    private func song(
        title: String,
        duration: TimeInterval = 180,
        elapsed: TimeInterval = 0,
        timestamp: TimeInterval? = nil
    ) -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
            playbackState: .playing,
            title: title,
            artist: "Artist",
            album: "Album",
            duration: duration,
            elapsedTime: elapsed,
            timestamp: timestamp
        )
    }
}

private actor DelayedLyricsLookup: LyricsLookingUp {
    let delays: [String: Int]

    init(delays: [String: Int]) {
        self.delays = delays
    }

    func lyrics(for song: NowPlayingSnapshot) async throws -> LyricsDocument {
        if let milliseconds = delays[song.title] {
            try await Task.sleep(for: .milliseconds(milliseconds))
        }
        return LyricsDocument(
            lines: [LyricLine(time: 0, text: "\(song.title) lyric")]
        )
    }
}

private actor FixedLyricsLookup: LyricsLookingUp {
    let document: LyricsDocument

    init(document: LyricsDocument) {
        self.document = document
    }

    func lyrics(for song: NowPlayingSnapshot) async throws -> LyricsDocument {
        document
    }
}

private actor FailingLyricsLookup: LyricsLookingUp {
    func lyrics(for song: NowPlayingSnapshot) async throws -> LyricsDocument {
        throw LyricsError.notFound
    }
}

private struct FavoriteLookupStub: FavoriteLookingUp {
    let statuses: [String: FavoriteStatus]

    func status(for song: NowPlayingSnapshot) -> FavoriteStatus {
        statuses[song.title] ?? .unknown
    }
}

private final class RecordingMediaController: MediaControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var storedCommands: [MediaCommand] = []
    private var storedSeekPositions: [TimeInterval] = []

    var commands: [MediaCommand] {
        lock.withLock { storedCommands }
    }

    var seekPositions: [TimeInterval] {
        lock.withLock { storedSeekPositions }
    }

    func events() -> AsyncThrowingStream<NowPlayingSnapshot, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func send(_ command: MediaCommand) async throws {
        lock.withLock { storedCommands.append(command) }
    }

    func seek(to position: TimeInterval) async throws {
        lock.withLock { storedSeekPositions.append(position) }
    }

    func testRuntime() async throws {}
}

private final class CancellableMediaController: MediaControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var terminated = false

    var wasTerminated: Bool {
        lock.withLock { terminated }
    }

    func events() -> AsyncThrowingStream<NowPlayingSnapshot, any Error> {
        AsyncThrowingStream { continuation in
            continuation.onTermination = { [weak self] _ in
                self?.lock.withLock { self?.terminated = true }
            }
        }
    }

    func send(_ command: MediaCommand) async throws {}
    func testRuntime() async throws {}
}
