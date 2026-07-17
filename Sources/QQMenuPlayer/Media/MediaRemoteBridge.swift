import Foundation

public enum MediaRemoteError: Error, Equatable {
    case invalidPayload
}

public struct MediaRemoteEvent: Sendable, Equatable {
    public let snapshot: NowPlayingSnapshot

    public init(snapshot: NowPlayingSnapshot) {
        self.snapshot = snapshot
    }
}

public enum MediaRemoteDecoding {
    public static func decode(line: String) throws -> MediaRemoteEvent {
        let data = Data(line.utf8)
        let decoder = JSONDecoder()
        let event = try decoder.decode(WireEvent.self, from: data)

        guard let payload = event.payload,
              !payload.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let playing = payload.playing,
              let title = payload.title?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else {
            throw MediaRemoteError.invalidPayload
        }

        return MediaRemoteEvent(
            snapshot: NowPlayingSnapshot(
                bundleIdentifier: payload.bundleIdentifier,
                playbackState: playing ? .playing : .paused,
                title: title,
                artist: payload.artist ?? "",
                album: payload.album ?? "",
                duration: max(0, payload.duration ?? 0),
                elapsedTime: max(0, payload.elapsedTime ?? 0),
                timestamp: payload.timestamp,
                artworkData: payload.artworkData.flatMap { Data(base64Encoded: $0) },
                artworkMimeType: payload.artworkMimeType,
                contentItemIdentifier: payload.contentItemIdentifier,
                uniqueIdentifier: payload.uniqueIdentifier
            )
        )
    }
}

private struct WireEvent: Decodable {
    let payload: WireSnapshot?
}

private struct WireSnapshot: Decodable {
    let bundleIdentifier: String
    let playing: Bool?
    let title: String?
    let artist: String?
    let album: String?
    let duration: TimeInterval?
    let elapsedTime: TimeInterval?
    let timestamp: TimeInterval?
    let artworkData: String?
    let artworkMimeType: String?
    let contentItemIdentifier: String?
    let uniqueIdentifier: String?
}
