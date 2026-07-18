import SwiftUI

public struct MenuBarStatusView: View {
    @Bindable private var store: PlayerStore
    @Bindable private var preferences: PlayerPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let onOpen: () -> Void

    public init(
        store: PlayerStore,
        preferences: PlayerPreferences,
        onOpen: @escaping () -> Void
    ) {
        self.store = store
        self.preferences = preferences
        self.onOpen = onOpen
    }

    public var body: some View {
        Group {
            switch resolvedPresentation {
            case .compactIdle:
                Button(action: onOpen) {
                    Image(systemName: store.bridgeError == nil ? "waveform" : "waveform.badge.exclamationmark")
                        .font(.system(size: 13, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: MenuBarLayout.compactWidth, height: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.bridgeError == nil ? "QQ 音乐迷你播放器" : "媒体服务连接失败")

            case .expandedPlaying, .expandedPaused:
                expandedContent
            }
        }
    }

    private var expandedContent: some View {
        let songIdentity = store.snapshot?.songIdentity ?? "qq-music-empty"
        let currentLyric = store.lyricWindow(
            at: store.presentationTime
        ).current
        let secondaryText = preferences.showsMenuBarLyrics
            ? currentLyric?.text ?? lyricsPlaceholder
            : menuBarMetadata
        let secondaryIdentity = preferences.showsMenuBarLyrics
            ? lyricIdentity(currentLyric)
            : "metadata|\(menuBarMetadata)"

        return HStack(spacing: 5) {
            Button(action: onOpen) {
                HStack(spacing: 5) {
                    ZStack {
                        ArtworkView(
                            data: store.snapshot?.artworkData,
                            size: 18,
                            cornerRadius: 4
                        )
                        .id(songIdentity)
                        .transition(.opacity.combined(with: .scale(scale: 0.86)))
                    }
                    .frame(width: 18, height: 18)

                    ZStack(alignment: .leading) {
                        Text(store.snapshot?.title ?? "QQ 音乐")
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .id(songIdentity)
                            .transition(verticalReplacement)
                    }
                    .frame(maxWidth: 50, alignment: .leading)
                    .clipped()

                    ZStack(alignment: .leading) {
                        Text(secondaryText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .id(secondaryIdentity)
                            .transition(verticalReplacement)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
                }
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .help("打开详情")
            .accessibilityLabel("打开当前歌曲详情")

            Button {
                Task { try? await store.send(.togglePlayPause) }
            } label: {
                Image(
                    systemName: store.snapshot?.playbackState == .playing
                        ? "pause.fill"
                        : "play.fill"
                )
                .font(.system(size: 9, weight: .bold))
                .frame(width: 15, height: 18)
            }
            .buttonStyle(.plain)
            .help(store.snapshot?.playbackState == .playing ? "暂停" : "播放")
            .accessibilityLabel(store.snapshot?.playbackState == .playing ? "暂停" : "播放")
        }
        .padding(.horizontal, 4)
        .frame(height: 22)
        .animation(reduceMotion ? nil : .smooth(duration: 0.34), value: songIdentity)
        .animation(
            reduceMotion ? nil : .smooth(duration: 0.26),
            value: secondaryIdentity
        )
    }

    private var resolvedPresentation: MenuBarPresentation {
        MenuBarPresentationResolver.resolve(
            base: store.menuBarState.presentation,
            playbackState: store.snapshot?.playbackState,
            collapsesAfterPause: preferences.collapsesAfterPause
        )
    }

    private var menuBarMetadata: String {
        guard let snapshot = store.snapshot else { return "QQ 音乐" }
        if !snapshot.artist.isEmpty { return snapshot.artist }
        if !snapshot.album.isEmpty { return snapshot.album }
        return "QQ 音乐"
    }

    private var lyricsPlaceholder: String {
        switch store.lyricsLoadState {
        case .loading: "正在获取歌词…"
        case .unavailable: "暂未找到歌词"
        case .idle, .available: "等待歌词…"
        }
    }

    private var verticalReplacement: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 6)),
            removal: .opacity.combined(with: .offset(y: -6))
        )
    }

    private func lyricIdentity(_ line: LyricLine?) -> String {
        line.map { "\($0.time)|\($0.text)" } ?? "no-current-lyric"
    }
}
