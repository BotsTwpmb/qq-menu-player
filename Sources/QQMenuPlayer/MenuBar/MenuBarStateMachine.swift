import Foundation

public enum MenuBarPresentation: Sendable, Equatable {
    case expandedPlaying
    case expandedPaused(deadline: TimeInterval)
    case compactIdle
}

public struct MenuBarState: Sendable, Equatable {
    public static let initial = MenuBarState(
        presentation: .compactIdle,
        playbackState: .unavailable
    )

    public let presentation: MenuBarPresentation
    public let playbackState: PlaybackState

    public init(
        presentation: MenuBarPresentation,
        playbackState: PlaybackState
    ) {
        self.presentation = presentation
        self.playbackState = playbackState
    }
}

public enum MenuBarEvent: Sendable, Equatable {
    case playbackChanged(PlaybackState, now: TimeInterval)
    case timeAdvanced(now: TimeInterval)
    case sourceUnavailable
    case nonQQSource
}

public enum MenuBarStateMachine {
    public static let pauseExpansionDuration: TimeInterval = 15

    public static func reduce(
        state: MenuBarState,
        event: MenuBarEvent
    ) -> MenuBarState {
        switch event {
        case let .playbackChanged(playbackState, now):
            switch playbackState {
            case .playing:
                return MenuBarState(
                    presentation: .expandedPlaying,
                    playbackState: .playing
                )
            case .paused:
                return MenuBarState(
                    presentation: .expandedPaused(
                        deadline: now + pauseExpansionDuration
                    ),
                    playbackState: .paused
                )
            case .stopped, .unavailable:
                return compact(playbackState: playbackState)
            }

        case let .timeAdvanced(now):
            guard case let .expandedPaused(deadline) = state.presentation,
                  now >= deadline else {
                return state
            }
            return compact(playbackState: state.playbackState)

        case .sourceUnavailable:
            return compact(playbackState: .unavailable)

        case .nonQQSource:
            return compact(playbackState: .stopped)
        }
    }

    private static func compact(playbackState: PlaybackState) -> MenuBarState {
        MenuBarState(
            presentation: .compactIdle,
            playbackState: playbackState
        )
    }
}
