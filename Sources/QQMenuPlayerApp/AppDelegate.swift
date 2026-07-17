import AppKit
import QQMenuPlayer
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private let preferences = PlayerPreferences()
    private let launchAtLogin = LaunchAtLoginController()
    private var playerStore: PlayerStore?
    private var updateTimer: Timer?
    private var popoverPreference = PopoverPresentationPreference()
    private var settingsWindowController: NSWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let media: any MediaControlling
        if let paths = try? MediaRemoteRuntimePaths.bundled() {
            media = MediaRemoteBridge(paths: paths)
        } else {
            media = UnavailableMediaController()
        }

        let cacheDirectory = FileManager.default.urls(
            for: .cachesDirectory,
            in: .userDomainMask
        ).first?
            .appending(path: "QQMenuPlayer/Lyrics", directoryHint: .isDirectory)
            ?? FileManager.default.temporaryDirectory
                .appending(path: "QQMenuPlayer/Lyrics", directoryHint: .isDirectory)
        let httpClient = URLSessionLyricsHTTPClient()
        let lyrics = LyricsService(
            providers: [
                QQMusicLyricsProvider(client: httpClient),
                LRCLIBLyricsProvider(client: httpClient)
            ],
            cache: FileLyricsCache(directoryURL: cacheDirectory)
        )
        let store = PlayerStore(
            media: media,
            lyrics: lyrics,
            favorites: QQMusicFavoriteStore()
        )
        playerStore = store

        configurePopover(store: store)
        configureStatusItem(store: store)
        startUpdateTimer()
        store.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateTimer?.invalidate()
        playerStore?.stop()
    }

    private func configurePopover(store: PlayerStore) {
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.contentSize = NSSize(width: 330, height: 285)
        popover.contentViewController = NSHostingController(
            rootView: PlayerPopoverView(
                store: store,
                onPinChanged: { [weak self] isPinned in
                    self?.setPopoverPinned(isPinned)
                },
                onOpenSettings: { [weak self] in
                    self?.openSettings()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
    }

    private func configureStatusItem(store: PlayerStore) {
        let item = NSStatusBar.system.statusItem(
            withLength: MenuBarLayout.compactWidth
        )
        guard let button = item.button else { return }

        let hostingView = NSHostingView(
            rootView: MenuBarStatusView(
                store: store,
                preferences: preferences,
                onOpen: { [weak self] in
                    self?.togglePopover()
                }
            )
        )
        hostingView.frame = button.bounds
        hostingView.autoresizingMask = [.width, .height]
        button.addSubview(hostingView)
        button.toolTip = "QQ 音乐迷你播放器"
        statusItem = item
    }

    private func startUpdateTimer() {
        updateTimer = Timer.scheduledTimer(
            timeInterval: 0.25,
            target: self,
            selector: #selector(updatePresentation),
            userInfo: nil,
            repeats: true
        )
        if let updateTimer {
            RunLoop.main.add(updateTimer, forMode: .common)
        }
    }

    @objc private func updatePresentation() {
        guard let store = playerStore, let statusItem else { return }
        store.advanceTime()
        let presentation = MenuBarPresentationResolver.resolve(
            base: store.menuBarState.presentation,
            playbackState: store.snapshot?.playbackState,
            collapsesAfterPause: preferences.collapsesAfterPause
        )
        statusItem.length = MenuBarLayout.width(
            for: presentation,
            available: MenuBarLayout.maximumExpandedWidth
        )
    }

    private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            applyPopoverBehavior()
            popover.show(
                relativeTo: button.bounds,
                of: button,
                preferredEdge: .minY
            )
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func setPopoverPinned(_ isPinned: Bool) {
        popoverPreference.setPinned(isPinned)
        applyPopoverBehavior()
    }

    private func applyPopoverBehavior() {
        popover.behavior = popoverPreference.dismissesOnOutsideClick
            ? .transient
            : .applicationDefined
    }

    private func openSettings() {
        popover.performClose(nil)
        launchAtLogin.refresh()

        if settingsWindowController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 430, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "QQ Menu Player 设置"
            window.isReleasedWhenClosed = false
            window.center()
            window.contentViewController = NSHostingController(
                rootView: SettingsView(
                    preferences: preferences,
                    launchAtLogin: launchAtLogin
                )
            )
            settingsWindowController = NSWindowController(window: window)
        }

        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct UnavailableMediaController: MediaControlling {
    func events() -> AsyncThrowingStream<NowPlayingSnapshot, any Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: MediaRemoteError.missingRuntimeResources)
        }
    }

    func send(_ command: MediaCommand) async throws {
        throw MediaRemoteError.missingRuntimeResources
    }

    func testRuntime() async throws {
        throw MediaRemoteError.missingRuntimeResources
    }
}
