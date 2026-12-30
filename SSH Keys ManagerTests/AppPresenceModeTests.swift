import Observation
import XCTest
@testable import SSH_Keys_Manager

final class LocalizationTests: XCTestCase {
    func testBundledLanguagesHaveNativeNames() {
        let languages = L10n.availableLanguages
        XCTAssertFalse(languages.contains("Base"))
        for (code, name) in ["en": "English", "ru": "Русский", "zh-Hans": "简体中文"] {
            XCTAssertTrue(languages.contains(code), "Missing bundled language \(code)")
            XCTAssertEqual(L10n.nativeName(for: code), name)
        }
    }

    func testLanguageSelectionPersistsAndFallsBackToSystem() throws {
        let suite = "LocalizationTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localization = L10n(suiteName: suite)
        let system = try XCTUnwrap(Bundle.main.preferredLocalizations.first)
        XCTAssertNil(localization.language)
        XCTAssertEqual(localization.resolvedLocale, Locale(identifier: system))

        let resource: LocalizedStringResource = "Copied to clipboard"
        let changed = expectation(description: "A localized string observes language changes")
        _ = withObservationTracking {
            localization.resolve(resource)
        } onChange: {
            changed.fulfill()
        }
        localization.language = "ru"
        wait(for: [changed], timeout: 1)
        XCTAssertEqual(localization.resolve(resource), "Скопировано в буфер обмена")
        XCTAssertEqual(L10n(suiteName: suite).language, "ru")
        localization.language = "zh-Hans"
        XCTAssertEqual(localization.resolve(resource), "已复制到剪贴板")
        localization.language = "en"
        XCTAssertEqual(localization.resolve(resource), "Copied to clipboard")
        localization.language = nil
        XCTAssertNil(defaults.object(forKey: "appLanguage"))
        XCTAssertEqual(localization.resolvedLocale, Locale(identifier: system))

        defaults.set("unsupported", forKey: "appLanguage")
        XCTAssertNil(localization.language)
        XCTAssertEqual(localization.resolvedLocale, Locale(identifier: system))
    }

    func testKeyCountUsesPluralRulesOfSelectedLanguage() throws {
        let suite = "LocalizationTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localization = L10n(suiteName: suite)
        let counts = [1, 2, 5, 11, 21]
        localization.language = "ru"
        XCTAssertEqual(counts.map { localization.resolve("\($0) keys") },
                       ["1 ключ", "2 ключа", "5 ключей", "11 ключей", "21 ключ"])
        localization.language = "en"
        XCTAssertEqual(localization.resolve("\(1) keys"), "1 key")
        XCTAssertEqual(localization.resolve("\(2) keys"), "2 keys")
        localization.language = "zh-Hans"
        XCTAssertEqual(localization.resolve("\(2) keys"), "2 个密钥")
    }

    @MainActor
    func testNotificationUsesCurrentLanguageInsteadOfResourceLocale() {
        var resource: LocalizedStringResource = "Copied to clipboard"
        resource.locale = Locale(identifier: L10n.locale.language.languageCode == "ru" ? "en" : "ru")
        let notification = AppNotification(localizedMessage: resource, kind: .success)
        XCTAssertNotEqual(String(localized: resource), notification.message)
        XCTAssertEqual(notification.message, L10n.text("Copied to clipboard"))
    }
}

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
