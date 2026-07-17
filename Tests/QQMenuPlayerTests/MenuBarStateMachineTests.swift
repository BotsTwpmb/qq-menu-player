import Testing
@testable import QQMenuPlayer

@Suite("Smart menu bar state machine")
struct MenuBarStateMachineTests {
    @Test("Playing immediately expands")
    func playingImmediatelyExpands() {
        let state = MenuBarStateMachine.reduce(
            state: .initial,
            event: .playbackChanged(.playing, now: 100)
        )

        #expect(state.presentation == .expandedPlaying)
    }

    @Test("Pause stays expanded before fifteen seconds")
    func pauseStaysExpandedBeforeFifteenSeconds() {
        let paused = MenuBarStateMachine.reduce(
            state: .initial,
            event: .playbackChanged(.paused, now: 100)
        )
        let state = MenuBarStateMachine.reduce(
            state: paused,
            event: .timeAdvanced(now: 114.9)
        )

        #expect(state.presentation == .expandedPaused(deadline: 115))
    }

    @Test("Pause collapses at exactly fifteen seconds")
    func pauseCollapsesAtExactlyFifteenSeconds() {
        let paused = MenuBarStateMachine.reduce(
            state: .initial,
            event: .playbackChanged(.paused, now: 100)
        )
        let state = MenuBarStateMachine.reduce(
            state: paused,
            event: .timeAdvanced(now: 115)
        )

        #expect(state.presentation == .compactIdle)
    }

    @Test("Resuming cancels a pause deadline")
    func resumingCancelsPauseDeadline() {
        let paused = MenuBarStateMachine.reduce(
            state: .initial,
            event: .playbackChanged(.paused, now: 100)
        )
        let resumed = MenuBarStateMachine.reduce(
            state: paused,
            event: .playbackChanged(.playing, now: 114.9)
        )
        let state = MenuBarStateMachine.reduce(
            state: resumed,
            event: .timeAdvanced(now: 130)
        )

        #expect(state.presentation == .expandedPlaying)
    }

    @Test("Unavailable and non-QQ sources collapse immediately", arguments: [
        MenuBarEvent.sourceUnavailable,
        MenuBarEvent.nonQQSource
    ])
    func unavailableSourcesCollapse(event: MenuBarEvent) {
        let expanded = MenuBarState(
            presentation: .expandedPlaying,
            playbackState: .playing
        )

        let state = MenuBarStateMachine.reduce(state: expanded, event: event)

        #expect(state.presentation == .compactIdle)
    }
}
