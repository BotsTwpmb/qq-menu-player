import Foundation
import Testing
@testable import QQMenuPlayer

@Suite("Media snapshot decoding")
struct MediaSnapshotTests {
    @Test("Decodes QQ Music snapshot and artwork")
    func decodesQQMusicSnapshotAndBase64Artwork() throws {
        let json = #"{"type":"data","payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":true,"title":"起风了","artist":"买辣椒也用券","album":"起风了","duration":325,"elapsedTime":42,"timestamp":1000,"contentItemIdentifier":"qq-123","artworkData":"aGVsbG8="}}"#

        let event = try MediaRemoteDecoding.decode(line: json)

        #expect(event.snapshot.title == "起风了")
        #expect(event.snapshot.artist == "买辣椒也用券")
        #expect(event.snapshot.artworkData == Data("hello".utf8))
        #expect(event.snapshot.isQQMusic)
        #expect(event.snapshot.playbackState == .playing)
    }

    @Test("Rejects a payload without its mandatory title")
    func rejectsSnapshotWithoutMandatoryTitle() {
        #expect(throws: MediaRemoteError.self) {
            try MediaRemoteDecoding.decode(
                line: #"{"payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":true}}"#
            )
        }
    }

    @Test("Decodes the ISO 8601 timestamp emitted by the real adapter")
    func decodesISO8601Timestamp() throws {
        let event = try MediaRemoteDecoding.decode(
            line: #"{"type":"data","diff":false,"payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":true,"title":"我不难过","timestamp":"2026-07-17T07:31:29Z"}}"#
        )

        let expected = try #require(
            ISO8601DateFormatter().date(from: "2026-07-17T07:31:29Z")
        )
        #expect(event.snapshot.timestamp == expected.timeIntervalSince1970)
    }

    @Test("QQ Music temporary UUID changes do not create a false track change")
    func qqMusicIdentityIgnoresTemporaryUUID() {
        let first = NowPlayingSnapshot(
            bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
            playbackState: .playing,
            title: "时光倒流二十年",
            artist: "陈奕迅",
            album: "幸福",
            duration: 206,
            contentItemIdentifier: "B3F5CF9C-2437-41C6-A1DB-7F01130572F3"
        )
        let afterSeek = NowPlayingSnapshot(
            bundleIdentifier: NowPlayingSnapshot.qqMusicBundleIdentifier,
            playbackState: .paused,
            title: "时光倒流二十年",
            artist: "陈奕迅",
            album: "幸福",
            duration: 206,
            contentItemIdentifier: "AAE5DD64-63BA-4610-80C9-4F951D8DFD57"
        )

        #expect(first.songIdentity == afterSeek.songIdentity)
    }

    @Test("Missing artwork does not reject otherwise valid media")
    func acceptsMissingArtwork() throws {
        let event = try MediaRemoteDecoding.decode(
            line: #"{"payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":false,"title":"Song"}}"#
        )

        #expect(event.snapshot.artworkData == nil)
        #expect(event.snapshot.playbackState == .paused)
    }
}
