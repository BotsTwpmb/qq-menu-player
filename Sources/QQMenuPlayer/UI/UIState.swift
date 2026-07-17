import Foundation

public enum MenuBarLayout {
    public static let compactWidth: CGFloat = 26
    public static let minimumExpandedWidth: CGFloat = 160
    public static let maximumExpandedWidth: CGFloat = 190

    public static func width(
        for presentation: MenuBarPresentation,
        available: CGFloat
    ) -> CGFloat {
        switch presentation {
        case .compactIdle:
            compactWidth
        case .expandedPlaying, .expandedPaused:
            max(minimumExpandedWidth, min(maximumExpandedWidth, available))
        }
    }
}

public extension FavoriteStatus {
    var symbolName: String {
        switch self {
        case .liked: "heart.fill"
        case .notLiked: "heart"
        case .unknown: "heart.slash"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .liked: "已喜欢"
        case .notLiked: "未喜欢"
        case .unknown: "喜欢状态未知"
        }
    }
}

public enum PlayerTimeFormatter {
    public static func string(from time: TimeInterval) -> String {
        let seconds = Int(max(0, time).rounded(.down))
        return "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }
}

public struct PopoverPresentationPreference: Equatable, Sendable {
    public private(set) var isPinned = false

    public init() {}

    public var dismissesOnOutsideClick: Bool {
        !isPinned
    }

    public mutating func setPinned(_ isPinned: Bool) {
        self.isPinned = isPinned
    }
}

public enum MenuBarPresentationResolver {
    public static func resolve(
        base: MenuBarPresentation,
        playbackState: PlaybackState?,
        collapsesAfterPause: Bool
    ) -> MenuBarPresentation {
        if !collapsesAfterPause, playbackState == .paused {
            return .expandedPaused(deadline: .infinity)
        }
        return base
    }
}
