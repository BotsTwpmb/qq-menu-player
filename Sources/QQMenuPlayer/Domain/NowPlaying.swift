import Foundation

public enum PlaybackState: String, Sendable, Equatable {
    case playing
    case paused
    case stopped
    case unavailable
}

public enum FavoriteStatus: Sendable, Equatable {
    case liked
    case notLiked
    case unknown
}

public struct NowPlayingSnapshot: Sendable, Equatable {
    public static let qqMusicBundleIdentifier = "com.tencent.QQMusicMac"

    public let bundleIdentifier: String
    public let playbackState: PlaybackState
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let elapsedTime: TimeInterval
    public let timestamp: TimeInterval?
    public let artworkData: Data?
    public let artworkMimeType: String?
    public let contentItemIdentifier: String?
    public let uniqueIdentifier: String?

    public var isQQMusic: Bool {
        bundleIdentifier == Self.qqMusicBundleIdentifier
    }

    public var songIdentity: String {
        if isQQMusic {
            return "qq:" + [title, artist, album]
                .map(normalizedIdentityComponent)
                .joined(separator: "|")
        }
        if let contentItemIdentifier, !contentItemIdentifier.isEmpty {
            return "content:\(contentItemIdentifier)"
        }
        if let uniqueIdentifier, !uniqueIdentifier.isEmpty {
            return "unique:\(uniqueIdentifier)"
        }
        return [title, artist, album]
            .map(normalizedIdentityComponent)
            .joined(separator: "|")
    }

    private func normalizedIdentityComponent(_ value: String) -> String {
        value.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "zh_Hans_CN")
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public init(
        bundleIdentifier: String,
        playbackState: PlaybackState,
        title: String,
        artist: String = "",
        album: String = "",
        duration: TimeInterval = 0,
        elapsedTime: TimeInterval = 0,
        timestamp: TimeInterval? = nil,
        artworkData: Data? = nil,
        artworkMimeType: String? = nil,
        contentItemIdentifier: String? = nil,
        uniqueIdentifier: String? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.playbackState = playbackState
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.elapsedTime = elapsedTime
        self.timestamp = timestamp
        self.artworkData = artworkData
        self.artworkMimeType = artworkMimeType
        self.contentItemIdentifier = contentItemIdentifier
        self.uniqueIdentifier = uniqueIdentifier
    }
}
