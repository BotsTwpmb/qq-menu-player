import Testing
@testable import QQMenuPlayer

@Suite("UI state mappings")
struct UIStateTests {
    @Test("Favorite states have distinct symbols and labels", arguments: [
        (FavoriteStatus.liked, "heart.fill", "已喜欢"),
        (FavoriteStatus.notLiked, "heart", "未喜欢"),
        (FavoriteStatus.unknown, "heart.slash", "喜欢状态未知")
    ])
    func favoriteMappings(
        status: FavoriteStatus,
        symbol: String,
        label: String
    ) {
        #expect(status.symbolName == symbol)
        #expect(status.accessibilityLabel == label)
    }

    @Test("Collapsed width is fixed and expanded width stays in approved range")
    func menuBarWidths() {
        #expect(MenuBarLayout.width(for: .compactIdle, available: 300) == 26)
        #expect(MenuBarLayout.width(for: .expandedPlaying, available: 300) == 190)
        #expect(MenuBarLayout.width(for: .expandedPlaying, available: 170) == 170)
        #expect(MenuBarLayout.width(for: .expandedPaused(deadline: 10), available: 150) == 160)
    }

    @Test("Unknown media time is formatted without negative values")
    func timeFormatting() {
        #expect(PlayerTimeFormatter.string(from: -1) == "0:00")
        #expect(PlayerTimeFormatter.string(from: 65.8) == "1:05")
    }

    @Test("Popover dismisses outside by default and stays open only when pinned")
    func popoverPinPreference() {
        var preference = PopoverPresentationPreference()

        #expect(preference.dismissesOnOutsideClick)
        #expect(!preference.isPinned)

        preference.setPinned(true)
        #expect(!preference.dismissesOnOutsideClick)
        #expect(preference.isPinned)

        preference.setPinned(false)
        #expect(preference.dismissesOnOutsideClick)
        #expect(!preference.isPinned)
    }

    @Test("Pause collapse preference can keep paused media expanded")
    func pauseCollapsePreference() {
        let base = MenuBarPresentation.compactIdle

        #expect(
            MenuBarPresentationResolver.resolve(
                base: base,
                playbackState: .paused,
                collapsesAfterPause: false
            ) == .expandedPaused(deadline: .infinity)
        )
        #expect(
            MenuBarPresentationResolver.resolve(
                base: base,
                playbackState: .paused,
                collapsesAfterPause: true
            ) == .compactIdle
        )
        #expect(
            MenuBarPresentationResolver.resolve(
                base: base,
                playbackState: .stopped,
                collapsesAfterPause: false
            ) == .compactIdle
        )
    }
}
