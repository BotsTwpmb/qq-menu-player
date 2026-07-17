import SwiftUI

public struct PlayerPopoverView: View {
    @Bindable private var store: PlayerStore
    private let onQuit: () -> Void

    public init(store: PlayerStore, onQuit: @escaping () -> Void = {}) {
        self.store = store
        self.onQuit = onQuit
    }

    public var body: some View {
        VStack(spacing: 12) {
            if let error = store.bridgeError {
                errorView(error)
            } else if let snapshot = store.snapshot {
                hero(snapshot)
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

                Menu {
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
        .frame(height: 104)
    }

    private var lyricsView: some View {
        let window = store.lyricWindow()
        return VStack(spacing: 3) {
            Text(window.previous?.text ?? " ")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Text(window.current?.text ?? "暂未找到歌词")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
            Text(window.next?.text ?? " ")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func progressView(_ snapshot: NowPlayingSnapshot) -> some View {
        let elapsed = store.displayElapsed()
        return VStack(spacing: 3) {
            ProgressView(
                value: snapshot.duration > 0 ? elapsed : 0,
                total: max(snapshot.duration, 1)
            )
            .progressViewStyle(.linear)
            HStack {
                Text(PlayerTimeFormatter.string(from: elapsed))
                Spacer()
                Text(PlayerTimeFormatter.string(from: snapshot.duration))
            }
            .font(.system(size: 9, design: .rounded))
            .foregroundStyle(.tertiary)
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
}
