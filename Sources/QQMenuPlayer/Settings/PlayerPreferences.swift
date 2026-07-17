import Foundation
import Observation

@MainActor
@Observable
public final class PlayerPreferences {
    public var showsMenuBarLyrics: Bool {
        didSet {
            defaults.set(showsMenuBarLyrics, forKey: Keys.showsMenuBarLyrics)
        }
    }

    public var collapsesAfterPause: Bool {
        didSet {
            defaults.set(collapsesAfterPause, forKey: Keys.collapsesAfterPause)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        showsMenuBarLyrics = defaults.object(
            forKey: Keys.showsMenuBarLyrics
        ) as? Bool ?? true
        collapsesAfterPause = defaults.object(
            forKey: Keys.collapsesAfterPause
        ) as? Bool ?? true
    }

    private enum Keys {
        static let showsMenuBarLyrics = "showsMenuBarLyrics"
        static let collapsesAfterPause = "collapsesAfterPause"
    }
}
