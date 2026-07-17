import SwiftUI

public struct MenuBarStatusView: View {
    @Bindable private var store: PlayerStore
    private let onOpen: () -> Void

    public init(store: PlayerStore, onOpen: @escaping () -> Void) {
        self.store = store
        self.onOpen = onOpen
    }

    public var body: some View {
        Group {
            switch store.menuBarState.presentation {
            case .compactIdle:
                Image(systemName: store.bridgeError == nil ? "waveform" : "waveform.badge.exclamationmark")
                    .font(.system(size: 13, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: MenuBarLayout.compactWidth, height: 22)
                    .accessibilityLabel(store.bridgeError == nil ? "QQ 音乐迷你播放器" : "媒体服务连接失败")

            case .expandedPlaying, .expandedPaused:
                expandedContent
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }

    private var expandedContent: some View {
        HStack(spacing: 5) {
            ArtworkView(
                data: store.snapshot?.artworkData,
                size: 18,
                cornerRadius: 4
            )

            Text(store.snapshot?.title ?? "QQ 音乐")
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .frame(maxWidth: 50, alignment: .leading)

            Text(store.lyricWindow().current?.text ?? "暂无歌词")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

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
        .opacity(store.snapshot?.playbackState == .paused ? 0.72 : 1)
    }
}
