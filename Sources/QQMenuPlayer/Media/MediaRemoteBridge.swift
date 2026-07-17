import Foundation

public enum MediaRemoteError: Error, Equatable {
    case invalidPayload
    case missingRuntimeResources
    case processFailed(Int32)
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
                timestamp: payload.timestamp?.value,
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
    let timestamp: LossyTimestamp?
    let artworkData: String?
    let artworkMimeType: String?
    let contentItemIdentifier: String?
    let uniqueIdentifier: String?
}

private struct LossyTimestamp: Decodable {
    let value: TimeInterval?

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let seconds = try? container.decode(TimeInterval.self) {
            value = seconds
            return
        }
        if let string = try? container.decode(String.self) {
            value = ISO8601DateFormatter().date(from: string)?.timeIntervalSince1970
            return
        }
        value = nil
    }
}

public enum MediaCommand: Sendable, Equatable {
    case previous
    case togglePlayPause
    case next

    fileprivate var commandID: String {
        switch self {
        case .previous: "5"
        case .togglePlayPause: "2"
        case .next: "4"
        }
    }
}

public struct MediaRemoteRuntimePaths: Sendable, Equatable {
    public let scriptURL: URL
    public let frameworkURL: URL
    public let testClientURL: URL

    public init(
        scriptURL: URL,
        frameworkURL: URL,
        testClientURL: URL
    ) {
        self.scriptURL = scriptURL
        self.frameworkURL = frameworkURL
        self.testClientURL = testClientURL
    }

    public static func bundled(in bundle: Bundle = .main) throws -> Self {
        guard let resources = bundle.resourceURL else {
            throw MediaRemoteError.missingRuntimeResources
        }
        let directory = resources.appending(path: "MediaControl", directoryHint: .isDirectory)
        let paths = Self(
            scriptURL: directory.appending(path: "mediaremote-adapter.pl"),
            frameworkURL: directory.appending(path: "MediaRemoteAdapter.framework", directoryHint: .isDirectory),
            testClientURL: directory.appending(path: "MediaRemoteAdapterTestClient")
        )
        guard FileManager.default.fileExists(atPath: paths.scriptURL.path),
              FileManager.default.fileExists(atPath: paths.frameworkURL.path),
              FileManager.default.fileExists(atPath: paths.testClientURL.path) else {
            throw MediaRemoteError.missingRuntimeResources
        }
        return paths
    }
}

public struct MediaRemoteInvocation: Sendable, Equatable {
    public let executableURL: URL
    public let arguments: [String]

    public init(executableURL: URL, arguments: [String]) {
        self.executableURL = executableURL
        self.arguments = arguments
    }

    public static func stream(paths: MediaRemoteRuntimePaths) -> Self {
        invocation(
            paths: paths,
            commandArguments: ["stream", "--no-diff", "--debounce=100"]
        )
    }

    public static func runtimeTest(paths: MediaRemoteRuntimePaths) -> Self {
        invocation(paths: paths, commandArguments: ["test"])
    }

    public static func command(
        _ command: MediaCommand,
        paths: MediaRemoteRuntimePaths
    ) -> Self {
        invocation(paths: paths, commandArguments: ["send", command.commandID])
    }

    public static func seek(
        to position: TimeInterval,
        paths: MediaRemoteRuntimePaths
    ) -> Self {
        let maximumSeconds = Double(Int64.max) / 1_000_000
        let safePosition = position.isFinite
            ? min(max(0, position), maximumSeconds)
            : 0
        let microseconds = Int64((safePosition * 1_000_000).rounded())
        return invocation(
            paths: paths,
            commandArguments: ["seek", String(microseconds)]
        )
    }

    private static func invocation(
        paths: MediaRemoteRuntimePaths,
        commandArguments: [String]
    ) -> Self {
        Self(
            executableURL: URL(filePath: "/usr/bin/perl"),
            arguments: [
                paths.scriptURL.path,
                paths.frameworkURL.path,
                paths.testClientURL.path
            ] + commandArguments
        )
    }
}

public struct MediaRemoteLineBuffer: Sendable {
    private var data = Data()

    public init() {}

    public mutating func append(_ chunk: Data) -> [NowPlayingSnapshot] {
        data.append(chunk)
        var snapshots: [NowPlayingSnapshot] = []

        while let newline = data.firstIndex(of: 0x0A) {
            let lineData = data[..<newline]
            data.removeSubrange(...newline)
            guard let line = String(data: lineData, encoding: .utf8),
                  let event = try? MediaRemoteDecoding.decode(line: line) else {
                continue
            }
            snapshots.append(event.snapshot)
        }
        return snapshots
    }
}

public protocol MediaControlling: Sendable {
    func events() -> AsyncThrowingStream<NowPlayingSnapshot, any Error>
    func send(_ command: MediaCommand) async throws
    func seek(to position: TimeInterval) async throws
    func testRuntime() async throws
}

public extension MediaControlling {
    func seek(to position: TimeInterval) async throws {
        throw MediaRemoteError.missingRuntimeResources
    }
}

public final class MediaRemoteBridge: MediaControlling, @unchecked Sendable {
    private let paths: MediaRemoteRuntimePaths
    private let processLock = NSLock()
    private var activeStreamProcess: Process?

    public init(paths: MediaRemoteRuntimePaths) {
        self.paths = paths
    }

    public func events() -> AsyncThrowingStream<NowPlayingSnapshot, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else { return }
                do {
                    try self.runStream(continuation: continuation)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { [weak self] _ in
                task.cancel()
                self?.stopActiveStream()
            }
        }
    }

    public func send(_ command: MediaCommand) async throws {
        try await run(
            invocation: MediaRemoteInvocation.command(command, paths: paths)
        )
    }

    public func seek(to position: TimeInterval) async throws {
        try await run(
            invocation: MediaRemoteInvocation.seek(to: position, paths: paths)
        )
    }

    public func testRuntime() async throws {
        try await run(
            invocation: MediaRemoteInvocation.runtimeTest(paths: paths)
        )
    }

    private func runStream(
        continuation: AsyncThrowingStream<NowPlayingSnapshot, any Error>.Continuation
    ) throws {
        let invocation = MediaRemoteInvocation.stream(paths: paths)
        let process = Process()
        let output = Pipe()
        process.executableURL = invocation.executableURL
        process.arguments = invocation.arguments
        process.standardOutput = output
        process.standardError = FileHandle.standardError

        setActiveStream(process)
        defer { clearActiveStream(process) }
        try process.run()

        var buffer = MediaRemoteLineBuffer()
        while !Task.isCancelled {
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { break }
            for snapshot in buffer.append(chunk) {
                continuation.yield(snapshot)
            }
        }
        if process.isRunning { process.terminate() }
        process.waitUntilExit()

        guard Task.isCancelled || process.terminationStatus == 0 else {
            throw MediaRemoteError.processFailed(process.terminationStatus)
        }
        continuation.finish()
    }

    private func run(invocation: MediaRemoteInvocation) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let process = Process()
                    process.executableURL = invocation.executableURL
                    process.arguments = invocation.arguments
                    process.standardOutput = FileHandle.nullDevice
                    process.standardError = FileHandle.standardError
                    try process.run()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else {
                        throw MediaRemoteError.processFailed(process.terminationStatus)
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func setActiveStream(_ process: Process) {
        processLock.withLock {
            activeStreamProcess = process
        }
    }

    private func clearActiveStream(_ process: Process) {
        processLock.withLock {
            if activeStreamProcess === process {
                activeStreamProcess = nil
            }
        }
    }

    private func stopActiveStream() {
        processLock.withLock {
            if activeStreamProcess?.isRunning == true {
                activeStreamProcess?.terminate()
            }
        }
    }
}
