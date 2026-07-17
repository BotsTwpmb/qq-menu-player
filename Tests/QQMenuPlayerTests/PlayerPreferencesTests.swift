import Foundation
import Testing
@testable import QQMenuPlayer

@MainActor
@Suite("Player preferences")
struct PlayerPreferencesTests {
    @Test("New preferences use readable menu bar defaults")
    func defaults() {
        let defaults = isolatedDefaults()
        let preferences = PlayerPreferences(defaults: defaults)

        #expect(preferences.showsMenuBarLyrics)
        #expect(preferences.collapsesAfterPause)
    }

    @Test("Changes persist across preference instances")
    func persistence() {
        let defaults = isolatedDefaults()
        let preferences = PlayerPreferences(defaults: defaults)

        preferences.showsMenuBarLyrics = false
        preferences.collapsesAfterPause = false

        let restored = PlayerPreferences(defaults: defaults)
        #expect(!restored.showsMenuBarLyrics)
        #expect(!restored.collapsesAfterPause)
    }

    private func isolatedDefaults() -> UserDefaults {
        let suiteName = "PlayerPreferencesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}
