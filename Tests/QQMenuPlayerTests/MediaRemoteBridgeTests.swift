import Foundation
import Testing
@testable import QQMenuPlayer

@Suite("Bundled MediaRemote bridge")
struct MediaRemoteBridgeTests {
    private let paths = MediaRemoteRuntimePaths(
        scriptURL: URL(filePath: "/App/MediaControl/mediaremote-adapter.pl"),
        frameworkURL: URL(filePath: "/App/MediaControl/MediaRemoteAdapter.framework"),
        testClientURL: URL(filePath: "/App/MediaControl/MediaRemoteAdapterTestClient")
    )

    @Test("Stream invocation uses complete snapshots and debounce")
    func streamInvocation() {
        let invocation = MediaRemoteInvocation.stream(paths: paths)

        #expect(invocation.executableURL.path == "/usr/bin/perl")
        #expect(invocation.arguments == [
            paths.scriptURL.path,
            paths.frameworkURL.path,
            paths.testClientURL.path,
            "stream",
            "--no-diff",
            "--debounce=100"
        ])
    }

    @Test("Playback controls map to documented MediaRemote command IDs", arguments: [
        (MediaCommand.previous, "5"),
        (MediaCommand.togglePlayPause, "2"),
        (MediaCommand.next, "4")
    ])
    func commandInvocation(command: MediaCommand, commandID: String) {
        let invocation = MediaRemoteInvocation.command(command, paths: paths)

        #expect(invocation.arguments.suffix(2) == ["send", commandID])
    }

    @Test("Seek converts seconds to the adapter's microsecond position")
    func seekInvocation() {
        let invocation = MediaRemoteInvocation.seek(to: 12.345, paths: paths)

        #expect(invocation.arguments.suffix(2) == ["seek", "12345000"])
    }

    @Test("Line buffer handles partial chunks and skips malformed events")
    func lineBufferHandlesPartialChunks() {
        var buffer = MediaRemoteLineBuffer()
        let first = buffer.append(
            Data(#"{"payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":true,"title":"One"}}"#.utf8)
        )
        let second = buffer.append(
            Data("\nnot-json\n".utf8)
        )

        #expect(first.isEmpty)
        #expect(second.map(\.title) == ["One"])
    }

    @Test("Runtime test uses the adapter test command")
    func runtimeTestInvocation() {
        let invocation = MediaRemoteInvocation.runtimeTest(paths: paths)

        #expect(invocation.arguments.last == "test")
    }
}
