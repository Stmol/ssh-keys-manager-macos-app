import Foundation
import Observation

/// SwiftUI and background services read the same preference. Register reads
/// even inside text(_:) so a nested view can update without losing its state.
nonisolated final class L10n: Observable, Sendable {
    static let shared = L10n()
    static let availableLanguages = Bundle.main.localizations.filter {
        $0 != "Base" && Locale.Language(identifier: $0).languageCode?.isISOLanguage == true
    }.sorted()

    private static let languageKey = "appLanguage"
    private let registrar = ObservationRegistrar()

    private let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults? {
        guard let suiteName else { return .standard }
        return UserDefaults(suiteName: suiteName)
    }

    var language: String? {
        get {
            registrar.access(self, keyPath: \.language)
            guard let stored = defaults?.string(forKey: Self.languageKey),
                  Self.availableLanguages.contains(stored) else { return nil }
            return stored
        }
        set {
            registrar.withMutation(of: self, keyPath: \.language) {
                if let newValue, Self.availableLanguages.contains(newValue) {
                    defaults?.set(newValue, forKey: Self.languageKey)
                } else {
                    defaults?.removeObject(forKey: Self.languageKey)
                }
            }
        }
    }

    static var locale: Locale { shared.resolvedLocale }

    var resolvedLocale: Locale {
        let identifier = language
            ?? Bundle.main.preferredLocalizations.first(where: Self.availableLanguages.contains)
            ?? Bundle.main.developmentLocalization
            ?? "en"
        return Locale(identifier: identifier)
    }

    static func nativeName(for identifier: String) -> String {
        if identifier == "zh-Hans" { return "简体中文" }
        let locale = Locale(identifier: identifier)
        guard let name = locale.localizedString(forIdentifier: identifier) else { return identifier }
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

    static func text(_ resource: LocalizedStringResource) -> String {
        shared.resolve(resource)
    }

    func resolve(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = resolvedLocale
        return String(localized: resource)
    }
}

protocol AppPreferencesManaging {
    var sshDirectoryPath: String { get }
    var includeSubfolders: Bool { get }
    var subfolderScope: SSHSubfolderScope { get }
    var selectedSubfolders: [String] { get }
    var sshKeygenPath: String { get }
    var hostPropertyIndentation: SSHConfigHostPropertyIndentation { get }
    var configBackupLimit: Int { get }
    var isReadOnlyModeEnabled: Bool { get }
    var appAppearance: AppAppearance { get }
    var appPresenceMode: AppPresenceMode { get }
    var clipboardClearSeconds: Int { get }
    var confirmPrivateKeyCopy: Bool { get }
    func setSSHDirectoryPath(_ path: String)
    func setIncludeSubfolders(_ isEnabled: Bool)
    func setSubfolderScope(_ scope: SSHSubfolderScope)
    func setSelectedSubfolders(_ folders: [String])
    func setSSHKeygenPath(_ path: String)
    func setHostPropertyIndentation(_ indentation: SSHConfigHostPropertyIndentation)
    func setConfigBackupLimit(_ limit: Int)
    func setReadOnlyModeEnabled(_ isEnabled: Bool)
    func setAppAppearance(_ appearance: AppAppearance)
    func setAppPresenceMode(_ mode: AppPresenceMode)
    func setClipboardClearSeconds(_ seconds: Int)
    func setConfirmPrivateKeyCopy(_ isEnabled: Bool)
}

struct AppPreferences: AppPreferencesManaging {
    static let allowedClipboardClearSeconds = [0, 30, 60, 120, 300]
    static let defaultClipboardClearSeconds = 60

    private enum Keys {
        static let sshDirectoryPath = "sshDirectoryPath"
        static let includeSubfolders = "includeSubfolders"
        static let subfolderScope = "subfolderScope"
        static let selectedSubfolders = "selectedSubfolders"
        static let sshKeygenPath = "sshKeygenPath"
        static let hostPropertyIndentation = "hostPropertyIndentation"
        static let configBackupLimit = "configBackupLimit"
        static let isReadOnlyModeEnabled = "isReadOnlyModeEnabled"
        static let appAppearance = "appAppearance"
        static let appPresenceMode = "appPresenceMode"
        // Legacy keys of the pre-mode "Show in Menu Bar" / "Minimize to
        // Menu Bar" toggles: read once to migrate into appPresenceMode,
        // never written. Kept so an upgrade maps every user's combination
        // onto a presence mode (see `migratedLegacyPresenceMode()`).
        static let legacyMinimizeToMenuBarEnabled = "isMinimizeToMenuBarEnabled"
        static let legacyShowsMenuBarItem = "showsMenuBarItem"
        static let clipboardClearSeconds = "clipboardClearSeconds"
        static let confirmPrivateKeyCopy = "confirmPrivateKeyCopy"
    }

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    var sshDirectoryPath: String {
        let storedPath = userDefaults.string(forKey: Keys.sshDirectoryPath)
        return SSHWorkspacePath.normalizeDirectoryPath(storedPath ?? SSHWorkspacePath.defaultDirectoryPath)
    }

    var includeSubfolders: Bool {
        userDefaults.bool(forKey: Keys.includeSubfolders)
    }

    var subfolderScope: SSHSubfolderScope {
        guard let storedScope = userDefaults.string(forKey: Keys.subfolderScope) else {
            return .default
        }

        return SSHSubfolderScope(rawValue: storedScope) ?? .default
    }

    var selectedSubfolders: [String] {
        userDefaults.stringArray(forKey: Keys.selectedSubfolders) ?? []
    }

    var sshKeygenPath: String {
        let storedPath = userDefaults.string(forKey: Keys.sshKeygenPath)
        return ExternalToolPath.normalizeExecutablePath(
            storedPath ?? ExternalTool.sshKeygen.defaultPath,
            defaultPath: ExternalTool.sshKeygen.defaultPath
        )
    }

    var hostPropertyIndentation: SSHConfigHostPropertyIndentation {
        SSHConfigHostPropertyIndentation(rawValue: userDefaults.integer(forKey: Keys.hostPropertyIndentation)) ?? .default
    }

    var configBackupLimit: Int {
        SSHConfigBackupLimit.clamped(userDefaults.integer(forKey: Keys.configBackupLimit))
    }

    var isReadOnlyModeEnabled: Bool {
        userDefaults.bool(forKey: Keys.isReadOnlyModeEnabled)
    }

    var appAppearance: AppAppearance {
        guard let value = userDefaults.string(forKey: Keys.appAppearance) else { return .system }
        return AppAppearance(rawValue: value) ?? .system
    }

    var appPresenceMode: AppPresenceMode {
        guard let storedMode = userDefaults.string(forKey: Keys.appPresenceMode) else {
            let mode = migratedLegacyPresenceMode()
            if userDefaults.object(forKey: Keys.legacyMinimizeToMenuBarEnabled) != nil ||
                userDefaults.object(forKey: Keys.legacyShowsMenuBarItem) != nil {
                setAppPresenceMode(mode)
            }
            return mode
        }

        return AppPresenceMode(rawValue: storedMode) ?? .default
    }

    /// One-time migration from the legacy boolean pair onto the presence
    /// mode: "Minimize to Menu Bar" on meant a menu-bar-only app (the
    /// minimize flow hid the Dock icon), "Show in Menu Bar" off meant
    /// Dock only, and the untouched default (menu bar icon on, minimize
    /// off) maps to Dock and menu bar. Legacy keys are only read here.
    private func migratedLegacyPresenceMode() -> AppPresenceMode {
        if userDefaults.bool(forKey: Keys.legacyMinimizeToMenuBarEnabled) {
            return .menuBarOnly
        }

        if userDefaults.object(forKey: Keys.legacyShowsMenuBarItem) as? Bool == false {
            return .dockOnly
        }

        return .default
    }

    var clipboardClearSeconds: Int {
        guard let storedSeconds = userDefaults.object(forKey: Keys.clipboardClearSeconds) as? Int else {
            return Self.defaultClipboardClearSeconds
        }

        return Self.normalizedClipboardClearSeconds(storedSeconds)
    }

    var confirmPrivateKeyCopy: Bool {
        userDefaults.object(forKey: Keys.confirmPrivateKeyCopy) as? Bool ?? true
    }

    func setSSHDirectoryPath(_ path: String) {
        userDefaults.set(
            SSHWorkspacePath.normalizeDirectoryPath(path),
            forKey: Keys.sshDirectoryPath
        )
    }

    func setIncludeSubfolders(_ isEnabled: Bool) {
        userDefaults.set(isEnabled, forKey: Keys.includeSubfolders)
    }

    func setSubfolderScope(_ scope: SSHSubfolderScope) {
        userDefaults.set(scope.rawValue, forKey: Keys.subfolderScope)
    }

    func setSelectedSubfolders(_ folders: [String]) {
        userDefaults.set(folders, forKey: Keys.selectedSubfolders)
    }

    func setSSHKeygenPath(_ path: String) {
        userDefaults.set(
            ExternalToolPath.normalizeExecutablePath(
                path,
                defaultPath: ExternalTool.sshKeygen.defaultPath
            ),
            forKey: Keys.sshKeygenPath
        )
    }

    func setHostPropertyIndentation(_ indentation: SSHConfigHostPropertyIndentation) {
        userDefaults.set(indentation.rawValue, forKey: Keys.hostPropertyIndentation)
    }

    func setConfigBackupLimit(_ limit: Int) {
        userDefaults.set(SSHConfigBackupLimit.clamped(limit), forKey: Keys.configBackupLimit)
    }

    func setReadOnlyModeEnabled(_ isEnabled: Bool) {
        userDefaults.set(isEnabled, forKey: Keys.isReadOnlyModeEnabled)
    }

    func setAppAppearance(_ appearance: AppAppearance) {
        if appearance == .system {
            userDefaults.removeObject(forKey: Keys.appAppearance)
        } else {
            userDefaults.set(appearance.rawValue, forKey: Keys.appAppearance)
        }
    }

    func setAppPresenceMode(_ mode: AppPresenceMode) {
        userDefaults.set(mode.rawValue, forKey: Keys.appPresenceMode)
    }

    func setClipboardClearSeconds(_ seconds: Int) {
        userDefaults.set(
            Self.normalizedClipboardClearSeconds(seconds),
            forKey: Keys.clipboardClearSeconds
        )
    }

    func setConfirmPrivateKeyCopy(_ isEnabled: Bool) {
        userDefaults.set(isEnabled, forKey: Keys.confirmPrivateKeyCopy)
    }

    private static func normalizedClipboardClearSeconds(_ seconds: Int) -> Int {
        allowedClipboardClearSeconds.contains(seconds) ? seconds : defaultClipboardClearSeconds
    }
}
