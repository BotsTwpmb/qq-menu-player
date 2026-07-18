import Foundation
import Observation

public enum LyricsLoadState: Sendable, Equatable {
    case idle
    case loading
    case available
    case unavailable
}

@MainActor
@Observable
public final class PlayerStore {
    public private(set) var snapshot: NowPlayingSnapshot?
    public private(set) var lyrics: LyricsDocument?
    public private(set) var lyricsLoadState: LyricsLoadState = .idle
    public private(set) var favoriteStatus: FavoriteStatus = .unknown
    public private(set) var menuBarState: MenuBarState = .initial
    public private(set) var bridgeError: String?
    public private(set) var presentationTime = Date().timeIntervalSince1970

    @ObservationIgnored private let media: any MediaControlling
    @ObservationIgnored private let lyricsLookup: any LyricsLookingUp
    @ObservationIgnored private let favorites: any FavoriteLookingUp
    @ObservationIgnored private var mediaTask: Task<Void, Never>?
    @ObservationIgnored private var enrichmentTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    public init(
        media: any MediaControlling,
        lyrics: any LyricsLookingUp,
        favorites: any FavoriteLookingUp
    ) {
        self.media = media
        self.lyricsLookup = lyrics
        self.favorites = favorites
    }

    public func start() {
        mediaTask?.cancel()
        bridgeError = nil
        mediaTask = Task { [weak self] in
            await self?.listenForMedia()
        }
    }

    public func retryBridge() {
        start()
    }

    public func stop() {
        mediaTask?.cancel()
        mediaTask = nil
        enrichmentTask?.cancel()
        enrichmentTask = nil
    }

    public func apply(
        snapshot newSnapshot: NowPlayingSnapshot,
        now: TimeInterval = Date().timeIntervalSince1970
    ) {
        guard newSnapshot.isQQMusic else {
            clearForUnavailableSource(event: .nonQQSource)
            return
        }

        let isNewSong = snapshot?.songIdentity != newSnapshot.songIdentity
        snapshot = newSnapshot
        presentationTime = now
        menuBarState = MenuBarStateMachine.reduce(
            state: menuBarState,
            event: .playbackChanged(newSnapshot.playbackState, now: now)
        )

        guard isNewSong else { return }
        generation += 1
        let requestedGeneration = generation
        enrichmentTask?.cancel()
        lyrics = nil
        lyricsLoadState = .loading
        favoriteStatus = .unknown
        enrichmentTask = Task { [weak self] in
            await self?.enrich(
                song: newSnapshot,
                requestedGeneration: requestedGeneration
            )
        }
    }

    public func advanceTime(
        to now: TimeInterval = Date().timeIntervalSince1970
    ) {
        presentationTime = now
        menuBarState = MenuBarStateMachine.reduce(
            state: menuBarState,
            event: .timeAdvanced(now: now)
        )
    }

    public func displayElapsed(
        at now: TimeInterval = Date().timeIntervalSince1970
    ) -> TimeInterval {
        guard let snapshot else { return 0 }
        var elapsed = snapshot.elapsedTime
        if snapshot.playbackState == .playing,
           let timestamp = snapshot.timestamp {
            elapsed += max(0, now - timestamp)
        }
        elapsed = max(0, elapsed)
        return snapshot.duration > 0 ? min(elapsed, snapshot.duration) : elapsed
    }

    public func lyricWindow(
        at now: TimeInterval = Date().timeIntervalSince1970
    ) -> LyricWindow {
        lyrics?.window(at: displayElapsed(at: now))
            ?? LyricWindow(previous: nil, current: nil, next: nil)
    }

    public func send(_ command: MediaCommand) async throws {
        try await media.send(command)
    }

    public func seek(to position: TimeInterval) async throws {
        guard let snapshot, snapshot.duration > 0 else {
            throw MediaRemoteError.invalidPayload
        }
        let clampedPosition = min(max(0, position), snapshot.duration)
        try await media.seek(to: clampedPosition)
    }

    private func listenForMedia() async {
        do {
            try await media.testRuntime()
            for try await event in media.events() {
                guard !Task.isCancelled else { return }
                apply(snapshot: event)
            }
            if !Task.isCancelled {
                clearForUnavailableSource(event: .sourceUnavailable)
            }
        } catch {
            guard !Task.isCancelled else { return }
            bridgeError = "无法连接系统媒体服务"
            clearForUnavailableSource(event: .sourceUnavailable)
        }
    }

    private func enrich(
        song: NowPlayingSnapshot,
        requestedGeneration: Int
    ) async {
        async let fetchedLyrics: LyricsDocument? = try? lyricsLookup.lyrics(for: song)
        let favoriteLookup = favorites
        async let fetchedFavorite: FavoriteStatus = Task.detached(priority: .utility) {
            favoriteLookup.status(for: song)
        }.value

        let (newLyrics, newFavorite) = await (fetchedLyrics, fetchedFavorite)
        guard !Task.isCancelled,
              generation == requestedGeneration,
              snapshot?.songIdentity == song.songIdentity else {
            return
        }
        lyrics = newLyrics
        lyricsLoadState = newLyrics == nil ? .unavailable : .available
        favoriteStatus = newFavorite
    }

    private func clearForUnavailableSource(event: MenuBarEvent) {
        generation += 1
        enrichmentTask?.cancel()
        snapshot = nil
        lyrics = nil
        lyricsLoadState = .idle
        favoriteStatus = .unknown
        menuBarState = MenuBarStateMachine.reduce(
            state: menuBarState,
            event: event
        )
    }
}
