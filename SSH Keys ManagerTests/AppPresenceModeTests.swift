import XCTest
@testable import SSH_Keys_Manager

/// Migration of the legacy "Show in Menu Bar" / "Minimize to Menu Bar"
/// boolean pair onto the single `AppPresenceMode` setting. Legacy keys are
/// read once when no mode is stored; the four possible legacy combinations
/// must map onto the three modes so every upgrading user lands in a state
/// where the running app is reachable (the pre-rework "minimize on, menu
/// bar icon off" combination left the app with neither).
final class AppPresenceModeTests: XCTestCase {
    func testMigratesMinimizeEnabledWithMenuBarIconOnToMenuBarOnly() throws {
        let preferences = try makePreferences(legacyMinimizeToMenuBar: true, legacyShowsMenuBarItem: true)

        XCTAssertEqual(preferences.appPresenceMode, .menuBarOnly)
    }

    func testMigratesMinimizeEnabledWithMenuBarIconOffToMenuBarOnly() throws {
        let preferences = try makePreferences(legacyMinimizeToMenuBar: true, legacyShowsMenuBarItem: false)

        XCTAssertEqual(preferences.appPresenceMode, .menuBarOnly)
    }

    func testMigratesMinimizeDisabledWithMenuBarIconOffToDockOnly() throws {
        let preferences = try makePreferences(legacyMinimizeToMenuBar: false, legacyShowsMenuBarItem: false)

        XCTAssertEqual(preferences.appPresenceMode, .dockOnly)
    }

    func testMigratesMinimizeDisabledWithMenuBarIconOnToDockAndMenuBar() throws {
        let preferences = try makePreferences(legacyMinimizeToMenuBar: false, legacyShowsMenuBarItem: true)

        XCTAssertEqual(preferences.appPresenceMode, .dockAndMenuBar)
    }

    func testMigrationPersistsAcrossLaunchesAfterLegacySettingsChange() throws {
        let suite = "AppPresenceModeTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(true, forKey: "isMinimizeToMenuBarEnabled")
        XCTAssertEqual(AppPreferences(userDefaults: defaults).appPresenceMode, .menuBarOnly)
        defaults.removeObject(forKey: "isMinimizeToMenuBarEnabled")
        XCTAssertEqual(AppPreferences(userDefaults: defaults).appPresenceMode, .menuBarOnly)
    }

    func testStoredModeWinsOverLegacyKeys() throws {
        let preferences = try makePreferences(legacyMinimizeToMenuBar: true, legacyShowsMenuBarItem: false)
        preferences.setAppPresenceMode(.dockOnly)

        XCTAssertEqual(preferences.appPresenceMode, .dockOnly)
    }

    func testInvalidStoredRawValueFallsBackToDefault() throws {
        let suiteName = "AppPresenceModeTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        userDefaults.set("not-a-mode", forKey: "appPresenceMode")

        let preferences = AppPreferences(userDefaults: userDefaults)

        XCTAssertEqual(preferences.appPresenceMode, .dockAndMenuBar)
    }

    func testPresenceModeRoundTripsThroughPreferences() throws {
        let suiteName = "AppPresenceModeTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)

        for mode in AppPresenceMode.allCases {
            preferences.setAppPresenceMode(mode)
            XCTAssertEqual(preferences.appPresenceMode, mode)
        }
    }

    func testPresenceModeSurfacesMatchModeMeaning() {
        XCTAssertFalse(AppPresenceMode.dockOnly.showsMenuBarExtra)
        XCTAssertTrue(AppPresenceMode.dockOnly.showsDockIcon)

        XCTAssertTrue(AppPresenceMode.menuBarOnly.showsMenuBarExtra)
        XCTAssertFalse(AppPresenceMode.menuBarOnly.showsDockIcon)

        XCTAssertTrue(AppPresenceMode.dockAndMenuBar.showsMenuBarExtra)
        XCTAssertTrue(AppPresenceMode.dockAndMenuBar.showsDockIcon)
    }

    private func makePreferences(
        legacyMinimizeToMenuBar: Bool,
        legacyShowsMenuBarItem: Bool
    ) throws -> AppPreferences {
        let suiteName = "AppPresenceModeTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.set(legacyMinimizeToMenuBar, forKey: "isMinimizeToMenuBarEnabled")
        userDefaults.set(legacyShowsMenuBarItem, forKey: "showsMenuBarItem")

        let preferences = AppPreferences(userDefaults: userDefaults)

        // The suite must stay alive until the assertion reads through the
        // preferences; tear it down after the caller finishes.
        addTeardownBlock {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        return preferences
    }
}
