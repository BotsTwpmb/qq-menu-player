import SwiftUI

public struct PlayerPopoverView: View {
    @Bindable private var store: PlayerStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrubPosition: TimeInterval = 0
    @State private var isScrubbing = false
    @State private var isPinned = false
    private let onPinChanged: (Bool) -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    public init(
        store: PlayerStore,
        onPinChanged: @escaping (Bool) -> Void = { _ in },
        onOpenSettings: @escaping () -> Void = {},
        onQuit: @escaping () -> Void = {}
    ) {
        self.store = store
        self.onPinChanged = onPinChanged
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
    }

    public var body: some View {
        VStack(spacing: 12) {
            if let error = store.bridgeError {
                errorView(error)
            } else if let snapshot = store.snapshot {
                animatedHero(snapshot)
                lyricsView
                progressView(snapshot)
                controls
            } else {
                emptyView
            }
        }
        .padding(16)
        .frame(width: 330, height: 285)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onChange(of: store.snapshot?.songIdentity) {
            isScrubbing = false
            scrubPosition = store.displayElapsed(at: store.presentationTime)
        }
    }

    private func animatedHero(_ snapshot: NowPlayingSnapshot) -> some View {
        ZStack {
            hero(snapshot)
                .id(snapshot.songIdentity)
                .transition(trackReplacement)
        }
        .frame(height: 104)
        .animation(
            reduceMotion ? nil : .smooth(duration: 0.38),
            value: snapshot.songIdentity
        )
    }

    private func hero(_ snapshot: NowPlayingSnapshot) -> some View {
        HStack(spacing: 13) {
            ArtworkView(data: snapshot.artworkData, size: 92, cornerRadius: 14)
                .shadow(color: .black.opacity(0.16), radius: 10, y: 4)

            VStack(alignment: .leading, spacing: 5) {
                Text(snapshot.title)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(2)
                Text(snapshot.artist.isEmpty ? "未知歌手" : snapshot.artist)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(snapshot.album.isEmpty ? "未知专辑" : snapshot.album)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 8) {
                Image(systemName: store.favoriteStatus.symbolName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(favoriteColor)
                    .frame(width: 24, height: 24)
                    .accessibilityLabel(store.favoriteStatus.accessibilityLabel)
                    .help(store.favoriteStatus.accessibilityLabel)

                Button {
                    isPinned.toggle()
                    onPinChanged(isPinned)
                } label: {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isPinned ? Color.white : Color.secondary)
                        .frame(width: 24, height: 24)
                        .background(
                            isPinned
                                ? Color.accentColor
                                : Color.primary.opacity(0.07)
                        )
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help(isPinned ? "取消固定详情页" : "固定详情页")
                .accessibilityLabel(isPinned ? "取消固定详情页" : "固定详情页")

                Menu {
                    Button {
                        onOpenSettings()
                    } label: {
                        Label("设置…", systemImage: "gearshape")
                    }

                    Divider()

                    Button("退出 QQ Menu Player", role: .destructive) {
                        onQuit()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("更多")
                .accessibilityLabel("更多")
            }
        }
    }

    private var lyricsView: some View {
        let window = store.lyricWindow(at: store.presentationTime)
        return ZStack {
            VStack(spacing: 3) {
                Text(window.previous?.text ?? " ")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Text(window.current?.text ?? lyricsPlaceholder)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(window.next?.text ?? " ")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            .id(lyricIdentity(window.current))
            .transition(lyricReplacement)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 43, maxHeight: 43)
        .clipped()
        .animation(
            reduceMotion ? nil : .smooth(duration: 0.28),
            value: window.current?.time
        )
        .accessibilityElement(children: .combine)
    }

    private var lyricsPlaceholder: String {
        switch store.lyricsLoadState {
        case .loading: "正在获取歌词…"
        case .unavailable: "暂未找到歌词"
        case .idle, .available: "等待歌词…"
        }
    }

    private func progressView(_ snapshot: NowPlayingSnapshot) -> some View {
        let elapsed = displayedPosition(for: snapshot)
        return VStack(spacing: 3) {
            Slider(
                value: Binding(
                    get: { displayedPosition(for: snapshot) },
                    set: { scrubPosition = $0 }
                ),
                in: 0...max(snapshot.duration, 1),
                onEditingChanged: handleScrubbing
            )
            .controlSize(.mini)
            .tint(.primary)
            .disabled(snapshot.duration <= 0)
            .help("点击或拖动以调整播放进度")
            .accessibilityLabel("播放进度")
            .accessibilityValue(PlayerTimeFormatter.string(from: elapsed))
            HStack {
                Text(PlayerTimeFormatter.string(from: elapsed))
                Spacer()
                Text(PlayerTimeFormatter.string(from: snapshot.duration))
            }
            .font(.system(size: 9, design: .rounded))
            .foregroundStyle(.tertiary)
        }
    }

    private func displayedPosition(
        for snapshot: NowPlayingSnapshot
    ) -> TimeInterval {
        if isScrubbing { return scrubPosition }
        return store.displayElapsed(at: store.presentationTime)
    }

    private func handleScrubbing(_ editing: Bool) {
        if editing {
            scrubPosition = store.displayElapsed(at: store.presentationTime)
            isScrubbing = true
            return
        }

        let requestedPosition = scrubPosition
        Task {
            try? await store.seek(to: requestedPosition)
            isScrubbing = false
        }
    }

    private var controls: some View {
        HStack(spacing: 28) {
            controlButton("backward.fill", label: "上一首", command: .previous, size: 16)
            controlButton(
                store.snapshot?.playbackState == .playing ? "pause.fill" : "play.fill",
                label: store.snapshot?.playbackState == .playing ? "暂停" : "播放",
                command: .togglePlayPause,
                size: 19,
                prominent: true
            )
            controlButton("forward.fill", label: "下一首", command: .next, size: 16)
        }
        .frame(maxWidth: .infinity)
    }

    private func controlButton(
        _ symbol: String,
        label: String,
        command: MediaCommand,
        size: CGFloat,
        prominent: Bool = false
    ) -> some View {
        Button {
            Task { try? await store.send(command) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: prominent ? 42 : 30, height: prominent ? 42 : 30)
                .background(prominent ? Color.primary.opacity(0.09) : .clear)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private var emptyView: some View {
        ContentUnavailableView(
            "打开 QQ 音乐开始播放",
            systemImage: "music.note",
            description: Text("播放器会在这里显示封面、歌词和常用控制。")
        )
    }

    private func errorView(_ error: String) -> some View {
        ContentUnavailableView {
            Label("媒体服务暂不可用", systemImage: "exclamationmark.triangle")
        } description: {
            Text(error)
        } actions: {
            Button("重试") { store.retryBridge() }
                .keyboardShortcut(.defaultAction)
        }
    }

    private var favoriteColor: Color {
        switch store.favoriteStatus {
        case .liked: .pink
        case .notLiked: .primary
        case .unknown: .secondary
        }
    }

    private var trackReplacement: AnyTransition {
        .asymmetric(
            insertion: .opacity
                .combined(with: .offset(y: 7))
                .combined(with: .scale(scale: 0.985)),
            removal: .opacity
                .combined(with: .offset(y: -7))
                .combined(with: .scale(scale: 0.985))
        )
    }

    private var lyricReplacement: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)),
            removal: .opacity.combined(with: .offset(y: -8))
        )
    }

    private func lyricIdentity(_ line: LyricLine?) -> String {
        line.map { "\($0.time)|\($0.text)" } ?? "no-current-lyric"
    }
}
