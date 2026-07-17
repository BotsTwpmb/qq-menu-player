# QQ Music Menu Bar Player Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native Apple-silicon macOS menu-bar mini player for QQ Music that shows a smart expanding now-playing bar and a polished compact control panel with synchronized lyrics and read-only liked status.

**Architecture:** A SwiftPM executable owns an `NSStatusItem` and `NSPopover`, while an observable `PlayerStore` combines three isolated adapters: a bundled MediaRemote process bridge, a cancellable lyrics service, and a read-only QQ Music SQLite favorite lookup. Pure domain/state-machine code remains independent of AppKit so critical behavior is covered with fast unit tests.

**Tech Stack:** Swift 6.1, SwiftUI, AppKit, Foundation, SQLite3, Swift Package Manager, XCTest, `/usr/bin/perl`, bundled `media-control`/`mediaremote-adapter` v0.7.6 (BSD-3-Clause).

## Global Constraints

- Target the user's Apple-silicon Mac running macOS 26.5.1 and QQ Music 10.3.0; v1 uses macOS 26 as its deployment floor because the available standalone Swift 6.3 test runtime requires it.
- Produce a menu-bar-only app (`LSUIElement=true`) with no Dock icon and no ordinary main window.
- Playing state uses a 160–190 pt smart bar; paused state remains expanded for exactly 15 seconds, then collapses to a 26 pt icon; unavailable/non-QQ media remains collapsed.
- The expanded popover is approximately 330 × 285 pt and uses the approved horizontally balanced layout.
- Favorite status is read-only: filled heart means liked, outline means confirmed unliked, gray heart means unknown; never write to QQ Music's database.
- Read the database with SQLite read-only flags at `~/Library/Containers/com.tencent.QQMusicMac/Data/Library/Application Support/QQMusicMac/qqmusic.sqlite`.
- Prefer a stable MediaRemote content identifier for favorite matching; only use normalized title/artist/album fallback when it yields one unambiguous row.
- Lyrics use a cache-first provider chain: QQ Music public endpoint first, LRCLIB second; absence or network failure must not break playback controls.
- Runtime must not require Homebrew. Packaging may use Homebrew to fetch the pinned Apple-silicon bottle, verify SHA-256 `61b1b49fe47ac7722c22e8bfc966c77b95780a75dbf4d6893f90136dccb197b6`, and copy its runtime files into the app bundle.
- Do not collect credentials, analytics, or listening history; do not upload local database contents.
- Every behavioral production change follows red-green-refactor; UI-only composition is verified by compile, launch, and manual QA.

## File Map

- `Package.swift`: SwiftPM executable/test targets and SQLite linkage.
- `Sources/QQMenuPlayer/Domain/NowPlaying.swift`: shared media, lyric, favorite, and presentation value types.
- `Sources/QQMenuPlayer/Media/MediaRemoteBridge.swift`: process protocol, JSON decoding, stream lifecycle, and transport commands.
- `Sources/QQMenuPlayer/MenuBar/MenuBarStateMachine.swift`: deterministic expanded/collapsed transitions.
- `Sources/QQMenuPlayer/Lyrics/LyricsService.swift`: LRC parsing, provider fallback, cache, and cancellation-safe result API.
- `Sources/QQMenuPlayer/Favorites/QQMusicFavoriteStore.swift`: read-only SQLite queries and ambiguity handling.
- `Sources/QQMenuPlayer/Player/PlayerStore.swift`: main-actor orchestration and stale-result rejection.
- `Sources/QQMenuPlayer/UI/MenuBarStatusView.swift`: compact status-item content.
- `Sources/QQMenuPlayer/UI/PlayerPopoverView.swift`: 330 × 285 balanced panel.
- `Sources/QQMenuPlayer/App/AppDelegate.swift`: AppKit lifecycle, status item, popover, timers, and wiring.
- `Sources/QQMenuPlayer/App/QQMenuPlayerMain.swift`: application entry point.
- `Sources/QQMenuPlayer/Resources/`: packaged helper files copied by the build script.
- `Tests/QQMenuPlayerTests/`: focused domain, adapter, and orchestration tests.
- `scripts/vendor_media_control.sh`: pinned bridge extraction.
- `scripts/build_app.sh`: release build and `.app` assembly.
- `scripts/smoke_test.sh`: bundle and helper self-test.
- `README.md`: build, permissions, limitations, and manual QA.

---

### Task 1: Swift package and media snapshot decoding

**Files:**
- Create: `Package.swift`
- Create: `Sources/QQMenuPlayer/Domain/NowPlaying.swift`
- Create: `Sources/QQMenuPlayer/Media/MediaRemoteBridge.swift`
- Create: `Tests/QQMenuPlayerTests/MediaSnapshotTests.swift`

**Interfaces:**
- Produces: `NowPlayingSnapshot`, `PlaybackState`, `FavoriteStatus`, `MediaRemoteEvent`, and `MediaRemoteDecoding.decode(line:) throws -> MediaRemoteEvent`.

- [ ] **Step 1: Write a failing decoder test**

```swift
func testDecodesQQMusicSnapshotAndBase64Artwork() throws {
    let json = #"{"type":"data","payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":true,"title":"起风了","artist":"买辣椒也用券","album":"起风了","duration":325,"elapsedTime":42,"contentItemIdentifier":"qq-123","artworkData":"aGVsbG8="}}"#
    let event = try MediaRemoteDecoding.decode(line: json)
    XCTAssertEqual(event.snapshot?.title, "起风了")
    XCTAssertEqual(event.snapshot?.artworkData, Data("hello".utf8))
    XCTAssertTrue(event.snapshot?.isQQMusic == true)
}

func testRejectsSnapshotWithoutMandatoryTitle() {
    XCTAssertThrowsError(try MediaRemoteDecoding.decode(line: #"{"payload":{"bundleIdentifier":"com.tencent.QQMusicMac","playing":true}}"#))
}
```

- [ ] **Step 2: Run the test and verify RED**

Run: `swift test --filter MediaSnapshotTests`

Expected: compilation fails because `MediaRemoteDecoding` and the domain types do not exist.

- [ ] **Step 3: Add the package and minimal decoder**

Define a macOS 26 executable target linked with `sqlite3`, a Swift Testing target, `PlaybackState` as `.playing/.paused/.stopped/.unavailable`, and a sendable `NowPlayingSnapshot`. Decode `payload` with a private `Decodable` wire type, require non-empty `bundleIdentifier` and `title`, default absent numeric values to zero, and base64-decode artwork without failing the entire event.

```swift
public enum MediaRemoteDecoding {
    public static func decode(line: String) throws -> MediaRemoteEvent {
        let wire = try JSONDecoder().decode(WireEvent.self, from: Data(line.utf8))
        guard let payload = wire.payload,
              !payload.bundleIdentifier.isEmpty,
              !payload.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MediaRemoteError.invalidPayload
        }
        return MediaRemoteEvent(snapshot: payload.snapshot)
    }
}
```

- [ ] **Step 4: Verify GREEN and the full suite**

Run: `swift test --filter MediaSnapshotTests && swift test`

Expected: both commands exit 0 with two passing tests.

- [ ] **Step 5: Commit**

```bash
git add Package.swift Sources/QQMenuPlayer/Domain Sources/QQMenuPlayer/Media Tests/QQMenuPlayerTests/MediaSnapshotTests.swift
git commit -m "feat: decode MediaRemote snapshots"
```

### Task 2: Smart menu-bar state machine

**Files:**
- Create: `Sources/QQMenuPlayer/MenuBar/MenuBarStateMachine.swift`
- Create: `Tests/QQMenuPlayerTests/MenuBarStateMachineTests.swift`

**Interfaces:**
- Consumes: `PlaybackState`.
- Produces: `MenuBarPresentation` (`.collapsed` or `.expanded`) and `MenuBarStateMachine.reduce(state:event:)`.

- [ ] **Step 1: Write failing boundary tests**

```swift
func testPlayingIsAlwaysExpanded() {
    XCTAssertEqual(reduce(.collapsed, .playbackChanged(.playing)), .expanded)
}

func testPauseCollapsesOnlyAtFifteenSeconds() {
    var state = reduce(.expanded, .playbackChanged(.paused))
    state = reduce(state, .pauseElapsed(14.9))
    XCTAssertEqual(state, .expanded)
    state = reduce(state, .pauseElapsed(15.0))
    XCTAssertEqual(state, .collapsed)
}

func testUnavailableAndNonQQMediaCollapseImmediately() {
    XCTAssertEqual(reduce(.expanded, .sourceUnavailable), .collapsed)
    XCTAssertEqual(reduce(.expanded, .nonQQSource), .collapsed)
}
```

- [ ] **Step 2: Verify RED**

Run: `swift test --filter MenuBarStateMachineTests`

Expected: compilation fails because the state-machine API is missing.

- [ ] **Step 3: Implement deterministic transitions**

Use a value-type state containing `presentation` (`expandedPlaying`, `expandedPaused(deadline:)`, or `compactIdle`), `playbackState`, and an injected monotonic clock value. Replace the deadline on every playback transition, ignore clock ticks unless paused, and compare with `>= deadline` so 14.9 seconds remains expanded and 15.0 collapses.

- [ ] **Step 4: Verify GREEN**

Run: `swift test --filter MenuBarStateMachineTests && swift test`

Expected: all state tests and the full suite pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/QQMenuPlayer/MenuBar Tests/QQMenuPlayerTests/MenuBarStateMachineTests.swift
git commit -m "feat: add smart menu bar state machine"
```

### Task 3: Synchronized lyric parsing, fallback, cache, and cancellation

**Files:**
- Create: `Sources/QQMenuPlayer/Lyrics/LyricsService.swift`
- Create: `Tests/QQMenuPlayerTests/LyricsServiceTests.swift`

**Interfaces:**
- Consumes: `NowPlayingSnapshot`.
- Produces: `LyricLine`, `LyricsDocument.currentLine(at:)`, `LyricsProvider.fetchLyrics(for:)`, and actor `LyricsService.lyrics(for:)`.

- [ ] **Step 1: Write failing parser and fallback tests**

```swift
func testParsesMultipleTimestampsAndSelectsCurrentLine() throws {
    let document = try LRCParser.parse("[00:10.00][00:12.50]风吹过来\n[00:20.00]下一句")
    XCTAssertEqual(document.currentLine(at: 12.6)?.text, "风吹过来")
    XCTAssertEqual(document.currentLine(at: 19.9)?.text, "风吹过来")
}

func testFallsBackToSecondProviderAndCachesResult() async throws {
    let first = RecordingProvider(result: .failure(LyricsError.notFound))
    let second = RecordingProvider(result: .success("[00:01.00]hello"))
    let service = LyricsService(providers: [first, second], cache: MemoryLyricsCache())
    _ = try await service.lyrics(for: song)
    _ = try await service.lyrics(for: song)
    XCTAssertEqual(first.calls, 1)
    XCTAssertEqual(second.calls, 1)
}
```

- [ ] **Step 2: Verify RED**

Run: `swift test --filter LyricsServiceTests`

Expected: compilation fails because parser/provider/cache types are missing.

- [ ] **Step 3: Implement the minimal service**

Parse `[mm:ss.xx]` LRC tags and QQ-style `[start,duration]` QRC line tags with focused regular expressions, discard metadata tags, sort equal timestamps stably, apply a configurable millisecond offset, and return the last line whose timestamp is less than or equal to elapsed time. Define `QQMusicLyricsProvider` and `LRCLIBLyricsProvider` over an injected `HTTPClient`; percent-encode title/artist/album/duration, impose a 5-second request timeout, and treat non-2xx/empty bodies as provider failure. Cache successful raw lyrics by a normalized `title|artist|album|duration` key under `~/Library/Caches/QQMenuPlayer/Lyrics` using atomic writes. Check `Task.checkCancellation()` before provider transitions and before caching.

- [ ] **Step 4: Add failure-path tests and verify GREEN**

Add exact tests for malformed timestamps, instrumental/no-lyrics results, both providers failing, canceled requests not writing cache, and a cache hit while offline.

Run: `swift test --filter LyricsServiceTests && swift test`

Expected: all lyric tests and the full suite pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/QQMenuPlayer/Lyrics Tests/QQMenuPlayerTests/LyricsServiceTests.swift
git commit -m "feat: add cached lyric provider chain"
```

### Task 4: Read-only QQ Music liked-status lookup

**Files:**
- Create: `Sources/QQMenuPlayer/Favorites/QQMusicFavoriteStore.swift`
- Create: `Tests/QQMenuPlayerTests/QQMusicFavoriteStoreTests.swift`

**Interfaces:**
- Consumes: `NowPlayingSnapshot` stable identifiers and metadata.
- Produces: `FavoriteLookingUp.status(for:) throws -> FavoriteStatus` and `QQMusicFavoriteStore(databaseURL:)`.

- [ ] **Step 1: Write failing exact/fallback/ambiguous tests**

Create a temporary SQLite database with `NEWFOLDERS`, `NEWFOLDERSONGS`, and `SONGS`; insert folder id 201 and representative song rows.

```swift
func testExactIdentifierMatchReturnsLiked() throws {
    let store = try fixtureStore(songs: [.init(id: "qq-123", title: "起风了", artist: "买辣椒也用券", album: "起风了")])
    XCTAssertEqual(try store.status(for: snapshot(id: "qq-123")), .liked)
}

func testUniqueMetadataFallbackReturnsLikedButAmbiguityIsUnknown() throws {
    XCTAssertEqual(try uniqueStore.status(for: snapshot(id: nil)), .liked)
    XCTAssertEqual(try duplicateStore.status(for: snapshot(id: nil)), .unknown)
}

func testMissingDatabaseIsUnknown() {
    XCTAssertEqual(try? missingStore.status(for: song), .unknown)
}
```

- [ ] **Step 2: Verify RED**

Run: `swift test --filter QQMusicFavoriteStoreTests`

Expected: compilation fails because `QQMusicFavoriteStore` is missing.

- [ ] **Step 3: Implement read-only lookup**

Open with `SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX`, set `PRAGMA query_only=ON`, resolve the liked folder using `NEWFOLDERS.folderid=201`, and query joins through `NEWFOLDERSONGS.seq = NEWFOLDERS.seq` and `NEWFOLDERSONGS.id/type = SONGS.id/type`. Bind all values; never interpolate media text into SQL. Return `.notLiked` only when the schema was read successfully and both exact and unambiguous fallback checks found no row; map missing/locked/schema-error/ambiguous cases to `.unknown`.

- [ ] **Step 4: Add adversarial tests and verify GREEN**

Add tests for quote characters, Unicode normalization, missing tables, a locked database, and duplicate title/artist with different albums.

Run: `swift test --filter QQMusicFavoriteStoreTests && swift test`

Expected: all favorite tests and full suite pass; test fixtures remain writable while production opens read-only.

- [ ] **Step 5: Commit**

```bash
git add Sources/QQMenuPlayer/Favorites Tests/QQMenuPlayerTests/QQMusicFavoriteStoreTests.swift
git commit -m "feat: read QQ Music liked status safely"
```

### Task 5: Bundled MediaRemote process bridge and controls

**Files:**
- Modify: `Sources/QQMenuPlayer/Media/MediaRemoteBridge.swift`
- Create: `Tests/QQMenuPlayerTests/MediaRemoteBridgeTests.swift`

**Interfaces:**
- Produces: `MediaControlling.events() -> AsyncThrowingStream<NowPlayingSnapshot, Error>`, `send(_ command: MediaCommand) async throws`, and `MediaCommand.previous/togglePlayPause/next`.

- [ ] **Step 1: Write failing process-argument and stream tests**

Inject a `ProcessLaunching` fake and assert the exact bundled invocation:

```swift
XCTAssertEqual(invocation.executableURL.path, "/usr/bin/perl")
XCTAssertEqual(invocation.arguments.suffix(3), ["stream", "--no-diff", "--debounce=100"])
XCTAssertEqual(try await bridge.send(.next).capturedCommand, "next")
```

Feed newline-delimited valid JSON, malformed JSON, non-QQ snapshots, and a nonzero process exit. Assert malformed lines are skipped with diagnostics, non-QQ snapshots are emitted for the store to collapse, and fatal exits finish the stream with one error rather than an immediate restart loop.

- [ ] **Step 2: Verify RED**

Run: `swift test --filter MediaRemoteBridgeTests`

Expected: compilation fails because the process bridge API is incomplete.

- [ ] **Step 3: Implement process isolation**

Resolve packaged files relative to `Bundle.main.resourceURL/MediaControl`, invoke `/usr/bin/perl mediaremote-adapter.pl MediaRemoteAdapter.framework MediaRemoteAdapterTestClient`, use `stream --no-diff --debounce=100`, read stdout by lines, drain stderr separately, and terminate the child in the stream cancellation handler. Map commands to `previous`, `toggle-play-pause`, and `next`. Run one `test` command at startup; retry a failed startup at 1, 2, and 4 seconds, then expose unavailable state with a user-triggered `retry()` method rather than entering a background restart loop.

- [ ] **Step 4: Verify GREEN**

Run: `swift test --filter MediaRemoteBridgeTests && swift test`

Expected: all bridge tests and full suite pass with no orphan child process.

- [ ] **Step 5: Commit**

```bash
git add Sources/QQMenuPlayer/Media Tests/QQMenuPlayerTests/MediaRemoteBridgeTests.swift
git commit -m "feat: stream and control bundled MediaRemote"
```

### Task 6: Main-actor player orchestration and stale-result protection

**Files:**
- Create: `Sources/QQMenuPlayer/Player/PlayerStore.swift`
- Create: `Tests/QQMenuPlayerTests/PlayerStoreTests.swift`

**Interfaces:**
- Consumes: `MediaControlling`, `LyricsLookingUp`, `FavoriteLookingUp`, and `MenuBarStateMachine`.
- Produces: `@MainActor final class PlayerStore: ObservableObject` with published snapshot, lyrics, favorite, menu-bar presentation, current lyric, and control methods.

- [ ] **Step 1: Write failing rapid-switch and pause-boundary tests**

```swift
func testLateLyricsFromPreviousTrackAreDiscarded() async {
    let store = makeStore()
    await media.emit(songA)
    await media.emit(songB)
    await lyrics.complete(songA, with: lyricsA)
    XCTAssertNil(store.lyricsForSongA)
    await lyrics.complete(songB, with: lyricsB)
    XCTAssertEqual(store.currentLyrics, lyricsB)
}

func testElapsedTimeUsesRemoteTimestampAndClampsToDuration() {
    store.apply(playingSnapshot(elapsed: 20, timestamp: now - 5, duration: 23))
    XCTAssertEqual(store.displayElapsed(at: now), 23)
}
```

- [ ] **Step 2: Verify RED**

Run: `swift test --filter PlayerStoreTests`

Expected: compilation fails because `PlayerStore` is missing.

- [ ] **Step 3: Implement minimal orchestration**

Keep one media stream task and one per-track enrichment task. On snapshot change, increment a generation token, cancel prior enrichment, clear stale cover/lyrics/favorite immediately, and only commit results whose generation and song identity still match. Update the current lyric from display elapsed time on a 250 ms timer while playing. Forward controls to the bridge without optimistically changing remote playback state. Convert all service errors to visible unavailable/unknown states instead of terminating the store.

- [ ] **Step 4: Add ten-switch stress test and verify GREEN**

Emit ten songs quickly and complete enrichment in reverse order; assert only song ten remains visible. Also test QQ Music closed, non-QQ source, missing artwork, missing lyrics, database unknown, and control failure.

Run: `swift test --filter PlayerStoreTests && swift test`

Expected: orchestration tests and full suite pass under Swift concurrency checks.

- [ ] **Step 5: Commit**

```bash
git add Sources/QQMenuPlayer/Player Tests/QQMenuPlayerTests/PlayerStoreTests.swift
git commit -m "feat: orchestrate now playing state"
```

### Task 7: Approved smart-bar and balanced popover UI

**Files:**
- Create: `Sources/QQMenuPlayer/UI/MenuBarStatusView.swift`
- Create: `Sources/QQMenuPlayer/UI/PlayerPopoverView.swift`
- Create: `Sources/QQMenuPlayer/App/AppDelegate.swift`
- Create: `Sources/QQMenuPlayer/App/QQMenuPlayerMain.swift`
- Create: `Tests/QQMenuPlayerTests/UIStateTests.swift`

**Interfaces:**
- Consumes: `PlayerStore` published state and controls.
- Produces: menu-bar-only application lifecycle.

- [ ] **Step 1: Write failing UI-state mapping tests**

```swift
func testFavoriteSymbolsHaveThreeDistinctAccessibleLabels() {
    XCTAssertEqual(FavoriteStatus.liked.symbolName, "heart.fill")
    XCTAssertEqual(FavoriteStatus.notLiked.symbolName, "heart")
    XCTAssertEqual(FavoriteStatus.unknown.accessibilityLabel, "喜欢状态未知")
}

func testCollapsedWidthIsTwentySixAndExpandedWidthIsBounded() {
    XCTAssertEqual(MenuBarLayout.width(for: .collapsed, available: 300), 26)
    XCTAssertEqual(MenuBarLayout.width(for: .expanded, available: 300), 190)
    XCTAssertEqual(MenuBarLayout.width(for: .expanded, available: 150), 160)
}
```

- [ ] **Step 2: Verify RED**

Run: `swift test --filter UIStateTests`

Expected: compilation fails because UI mappings are missing.

- [ ] **Step 3: Implement status item and popover**

Use `NSStatusItem.variableLength` with an `NSHostingView`. Collapsed content is one monochrome waveform icon at 26 pt. Expanded content is 18 pt rounded artwork, a fixed-priority title, one truncated live lyric line, and a compact play/pause glyph within 160–190 pt. Clicking anywhere toggles an `NSPopover` with `contentSize = NSSize(width: 330, height: 285)`.

Build the popover as: top 104 pt horizontal hero row (92 pt artwork, title/artist/album, trailing favorite glyph); a centered three-line lyric focus (previous/current/next); progress slider with elapsed/duration; bottom previous/play-next controls. Use system materials, 24 pt corner radius, restrained shadow, 12–16 pt spacing, SF Symbols, semantic colors, Reduce Motion checks, keyboard focus, tooltips, and Chinese accessibility labels. The favorite glyph has no action in v1. When the bridge is unavailable, replace controls with a concise error plus a `重试` button wired to `PlayerStore.retryBridge()`.

Set `NSApp.setActivationPolicy(.accessory)`, create no main window, close the popover on outside click, Escape, or a second status-item click, and retain the event monitor safely. The status item remains operable if artwork, lyrics, or favorite data is absent.

- [ ] **Step 4: Verify GREEN and compile the executable**

Run: `swift test --filter UIStateTests && swift test && swift build`

Expected: all tests pass and the executable compiles with no Swift warnings.

- [ ] **Step 5: Commit**

```bash
git add Sources/QQMenuPlayer/UI Sources/QQMenuPlayer/App Tests/QQMenuPlayerTests/UIStateTests.swift
git commit -m "feat: add menu bar player interface"
```

### Task 8: Vendor bridge, assemble app bundle, smoke-test, and document

**Files:**
- Create: `scripts/vendor_media_control.sh`
- Create: `scripts/build_app.sh`
- Create: `scripts/smoke_test.sh`
- Create: `Resources/Info.plist`
- Create: `THIRD_PARTY_NOTICES.md`
- Create: `README.md`
- Modify: `.gitignore`

**Interfaces:**
- Produces: `dist/QQMenuPlayer.app` containing `Contents/MacOS/QQMenuPlayer`, `Contents/Resources/MediaControl`, and `Contents/Info.plist`.

- [ ] **Step 1: Write the failing bundle smoke test**

```bash
#!/bin/zsh
set -euo pipefail
app="${1:-dist/QQMenuPlayer.app}"
test -x "$app/Contents/MacOS/QQMenuPlayer"
test -x "$app/Contents/Resources/MediaControl/MediaRemoteAdapterTestClient"
test -f "$app/Contents/Resources/MediaControl/mediaremote-adapter.pl"
test -d "$app/Contents/Resources/MediaControl/MediaRemoteAdapter.framework"
/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$app/Contents/Info.plist" | grep -qx true
```

- [ ] **Step 2: Verify RED**

Run: `zsh scripts/smoke_test.sh`

Expected: exits nonzero because `dist/QQMenuPlayer.app` does not exist.

- [ ] **Step 3: Implement deterministic vendoring and packaging**

`vendor_media_control.sh` must require `arm64`, run `env -u HOMEBREW_BOTTLE_DOMAIN brew fetch --force-bottle media-control`, locate the `0.7.6.arm64_tahoe` archive from `brew --cache`, verify the pinned SHA-256, extract to a temporary directory, and copy only `mediaremote-adapter.pl`, `MediaRemoteAdapterTestClient`, and `MediaRemoteAdapter.framework` into `Sources/QQMenuPlayer/Resources/MediaControl`. Preserve executable bits and copy the BSD license text into `THIRD_PARTY_NOTICES.md`. These small pinned runtime files are committed, so a clean checkout can run `build_app.sh` without Homebrew or network access; the vendor script is maintainer-only.

`build_app.sh` must run `swift build -c release`, recreate only the explicit `dist/QQMenuPlayer.app` path, copy the release executable and resources, copy `Resources/Info.plist`, then ad-hoc sign nested helper/framework items before signing the outer app using `/usr/bin/codesign --force --deep --sign -`. Do not remove or overwrite any path outside `dist/QQMenuPlayer.app` and `.build`.

`Info.plist` must include bundle id `app.qqmenuplayer.QQMenuPlayer`, display name `QQ Menu Player`, `LSUIElement=true`, minimum system version `26.0`, and version `0.1.0`.

- [ ] **Step 4: Verify bundle and helper self-test**

Run:

```bash
zsh scripts/vendor_media_control.sh
zsh scripts/build_app.sh
zsh scripts/smoke_test.sh dist/QQMenuPlayer.app
codesign --verify --deep --strict --verbose=2 dist/QQMenuPlayer.app
```

Expected: all commands exit 0; smoke test prints `QQMenuPlayer.app smoke test passed`; codesign reports the bundle is valid on disk.

- [ ] **Step 5: Run live acceptance QA**

Launch `dist/QQMenuPlayer.app`, then verify against real QQ Music 10.3.0:

1. No Dock icon or main window appears.
2. Playing expands within one update and shows correct cover/title/current lyric.
3. Previous, play/pause, and next each affect QQ Music exactly once.
4. Pause stays expanded at 14.9 seconds and collapses at 15.0 seconds.
5. A known liked song shows filled heart; known unliked shows outline; unavailable/ambiguous DB state shows gray unknown.
6. Ten rapid track changes end on the tenth song with no stale cover, lyric, or heart.
7. Missing artwork, offline lyrics, QQ Music closed, and a non-QQ media source remain controllable or collapse safely as specified.
8. Light/dark appearance, Reduce Motion, keyboard navigation, and VoiceOver labels remain legible.
9. With the popover closed and the app idle for five minutes, Activity Monitor shows average CPU below 1% and resident memory below 100 MB.

- [ ] **Step 6: Document build and known limitations**

Document the one-command build, first-launch instructions, local network use for lyric APIs, read-only database behavior, bridge retry policy, arm64-only v0.1 packaging, and troubleshooting commands. Clearly state that favorite mutation and Mac App Store distribution are outside v1.

- [ ] **Step 7: Final verification and commit**

Run: `swift test && zsh scripts/build_app.sh && zsh scripts/smoke_test.sh`

Expected: all tests pass, the release app rebuilds, and the smoke test passes.

```bash
git add .gitignore Resources scripts README.md THIRD_PARTY_NOTICES.md Sources/QQMenuPlayer/Resources
git commit -m "build: package QQ Menu Player app"
```
