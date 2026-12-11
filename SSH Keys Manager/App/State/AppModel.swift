import Foundation
import Observation

extension Notification.Name {
    static let appShowsMenuBarItemDidChange = Notification.Name("AppShowsMenuBarItemDidChange")
}

@MainActor
@Observable
final class AppModel {
    var selectedTab: AppTab = .keys
    /// Sidebar column width SHARED by both areas (owner decision, PR #17
    /// remark 5): the two tabs render one content column of the same width,
    /// and it must never jump on a tab switch. Observed from the active
    /// tab's sidebar content (owner decision 2026-12-09, round 6: the
    /// sidebar is a non-collapsible content column; the inactive tab's
    /// split tree is detached and reports nothing); the SidebarCollapseGuard
    /// re-applies this width to a tab's split when it re-attaches at a
    /// stale width.
    /// Drives the width-responsive toolbar: wide columns show the separate
    /// action buttons, narrow ones collapse the secondary actions into the
    /// "..." pull-down (owner decision, round 6) — on the SHARED width, so
    /// both tabs show the same cluster.
    var sidebarWidth: CGFloat = sidebarIdealColumnWidth
    /// Column width below which the full action set no longer fits above the
    /// sidebar and the toolbar switches to the Mail-style "..." pull-down
    /// (owner decision, round 6). Both areas share it: the button sets are
    /// identical in size and order.
    nonisolated static let sidebarToolbarWideMinimumWidth: CGFloat = 280
    nonisolated static let sidebarMinColumnWidth: CGFloat = 200
    nonisolated static let sidebarMaxColumnWidth: CGFloat = 480
    /// The sidebar column's ideal width — the width a fresh launch opens at
    /// (and the SidebarCollapseGuard restores a below-minimum column to).
    /// Above the 280pt toolbar threshold, so the full toolbar is always
    /// visible at startup. Single token for the declared
    /// `navigationSplitViewColumnWidth(ideal:)` of both areas and the guard.
    nonisolated static let sidebarIdealColumnWidth: CGFloat = 320

    /// Whether the toolbar shows the wide cluster [refresh][sort][…][primary]
    /// instead of the narrow [...][primary] pull-down. Exposed for unit tests
    /// so the 280pt threshold and its >= comparison stay frozen.
    nonisolated static func isSidebarToolbarWide(_ sidebarWidth: CGFloat) -> Bool {
        sidebarWidth >= sidebarToolbarWideMinimumWidth
    }
    var selectedKeyID: SSHKeyItem.ID?
    var selectedConfigEntryID: SSHConfigEntry.ID?
    var sshDirectoryPath: String
    var includeSubfolders: Bool {
        didSet {
            preferences.setIncludeSubfolders(includeSubfolders)
            Task {
                await refreshAvailableSubfolders()
            }
            loadKeys()
        }
    }
    var subfolderScope: SSHSubfolderScope {
        didSet {
            preferences.setSubfolderScope(subfolderScope)
            loadKeys()
        }
    }
    var selectedSubfolders: [String] {
        didSet {
            preferences.setSelectedSubfolders(selectedSubfolders)
            loadKeys()
        }
    }
    var availableSubfolders: [String] = []
    var sshKeygenPath: String
    var hostPropertyIndentation: SSHConfigHostPropertyIndentation {
        didSet {
            preferences.setHostPropertyIndentation(hostPropertyIndentation)
        }
    }
    var configBackupLimit: Int {
        didSet {
            let clampedLimit = SSHConfigBackupLimit.clamped(configBackupLimit)
            if configBackupLimit != clampedLimit {
                configBackupLimit = clampedLimit
            }

            preferences.setConfigBackupLimit(configBackupLimit)
        }
    }
    var isReadOnlyModeEnabled: Bool {
        didSet {
            preferences.setReadOnlyModeEnabled(isReadOnlyModeEnabled)
        }
    }
    var isMinimizeToMenuBarEnabled: Bool {
        didSet {
            preferences.setMinimizeToMenuBarEnabled(isMinimizeToMenuBarEnabled)
        }
    }
    var showsMenuBarItem: Bool {
        didSet {
            preferences.setShowsMenuBarItem(showsMenuBarItem)

            if oldValue != showsMenuBarItem {
                NotificationCenter.default.post(name: .appShowsMenuBarItemDidChange, object: nil)
            }
        }
    }
    var sshKeygenStatus: ExternalToolStatus

    var keys: [SSHKeyItem] {
        didSet { recomputeDisplayedKeys() }
    }
    var otherKeys: [SSHKeyItem] = [] {
        didSet { recomputeDisplayedKeys() }
    }
    var selectedKeyList: SSHKeyListKind = .all {
        didSet {
            recomputeDisplayedKeys()
            if !displayedKeys.contains(where: { $0.id == selectedKeyID }) {
                selectedKeyID = displayedKeys.first?.id
            }
        }
    }
    var searchText = "" {
        didSet { recomputeDisplayedKeys() }
    }
    var keySortOrder: SSHKeySortOrder = .createdDescending {
        didSet {
            keys = sortedKeys(keys)
            otherKeys = sortedKeys(otherKeys)
        }
    }

    var configSearchText = ""
    var configEntries: [SSHConfigEntry]
    var configSortOrder: SSHConfigSortOrder = .original {
        didSet {
            configEntries = sortedConfigEntries(originalConfigEntries)
        }
    }

    var isLoadingKeys = false
    var keyErrorMessage: String?
    var isLoadingConfig = false
    var configErrorMessage: String?
    var isConfigFileMissing = false
    var isCheckingConfigHosts = false
    var isChangingSSHDirectory = false
    var notification: AppNotification?
    var activeKeySheet: SSHKeysSheet?
    var activeConfigSheet: SSHConfigSheet?
    var activeKeyDetailSheet: SSHKeyDetailSheet?
    var configHostStatuses: [SSHConfigEntry.ID: SSHConfigHostReachabilityStatus] = [:]

    var originalConfigEntries: [SSHConfigEntry]
    let keyStorage: any SSHKeyStorageManaging
    let configStorage: any SSHConfigStorageManaging
    let hostReachabilityChecker: any SSHHostReachabilityChecking
    let keyActions: any SSHKeyActionHandling
    let preferences: any AppPreferencesManaging
    let workspaceValidator: any SSHWorkspaceValidating
    let externalToolValidator: ExternalToolValidator
    let privateKeyCopyConfirmer: any PrivateKeyCopyConfirming

    var activeKeyOperationCount = 0
    var activeConfigOperationCount = 0
    var activeDirectoryChangeCount = 0
    var loadedKeysDirectoryPath: String?
    var loadedConfigDirectoryPath: String?
    @ObservationIgnored var isPrivateKeyCopyConfirmationSuppressed = false
    @ObservationIgnored var configHostCheckGeneration = 0
    @ObservationIgnored var configHostReachabilityTask: Task<Void, Never>?

    init(
        keys: [SSHKeyItem] = [],
        configEntries: [SSHConfigEntry] = [],
        keyStore: SSHKeyStore? = nil,
        dependencies: AppModelDependencies? = nil
    ) {
        let resolvedKeyStore = keyStore ?? SSHKeyStore(
            sshKeygenURL: URL(fileURLWithPath: AppPreferences().sshKeygenPath)
        )
        let resolvedDependencies = dependencies ?? .live(keyStore: resolvedKeyStore)

        self.keys = keys.sortedBy(.createdDescending)
        self.configEntries = configEntries.sortedBy(.original)
        self.originalConfigEntries = configEntries
        self.keyStorage = resolvedDependencies.keyStorage
        self.configStorage = resolvedDependencies.configStorage
        self.hostReachabilityChecker = resolvedDependencies.hostReachabilityChecker
        self.keyActions = resolvedDependencies.keyActions
        self.preferences = resolvedDependencies.preferences
        self.workspaceValidator = resolvedDependencies.workspaceValidator
        self.externalToolValidator = resolvedDependencies.externalToolValidator
        self.privateKeyCopyConfirmer = resolvedDependencies.privateKeyCopyConfirmer
        self.sshDirectoryPath = resolvedDependencies.preferences.sshDirectoryPath
        self.includeSubfolders = resolvedDependencies.preferences.includeSubfolders
        self.subfolderScope = resolvedDependencies.preferences.subfolderScope
        self.selectedSubfolders = resolvedDependencies.preferences.selectedSubfolders
        self.sshKeygenPath = resolvedDependencies.preferences.sshKeygenPath
        self.hostPropertyIndentation = resolvedDependencies.preferences.hostPropertyIndentation
        self.configBackupLimit = resolvedDependencies.preferences.configBackupLimit
        self.isReadOnlyModeEnabled = resolvedDependencies.preferences.isReadOnlyModeEnabled
        self.isMinimizeToMenuBarEnabled = resolvedDependencies.preferences.isMinimizeToMenuBarEnabled
        self.showsMenuBarItem = resolvedDependencies.preferences.showsMenuBarItem
        // Quick status (path/existence/executability only) keeps init
        // synchronous; the functional subprocess probe runs off the main
        // thread and refines the status asynchronously.
        self.sshKeygenStatus = resolvedDependencies.externalToolValidator.quickStatus(
            for: .sshKeygen,
            path: resolvedDependencies.preferences.sshKeygenPath
        )
        selectedKeyID = self.keys.first?.id
        selectedConfigEntryID = self.configEntries.first?.id
        // DidSet hooks do not fire during init — seed the derived caches once.
        recomputeDisplayedKeys()
        recomputeSSHDirectoryRevealability()
        refreshSSHKeygenStatus()
    }

    /// Recomputes `displayedKeys` from its inputs. Called by the didSets of
    /// `keys`, `otherKeys`, `selectedKeyList`, and `searchText`.
    func recomputeDisplayedKeys() {
        let sourceKeys: [SSHKeyItem]
        switch selectedKeyList {
        case .all:
            sourceKeys = sortedKeys(keys + otherKeys)
        case .completePairs:
            sourceKeys = keys
        case .otherKeys:
            sourceKeys = otherKeys
        }

        if searchText.isEmpty {
            displayedKeys = sourceKeys
        } else {
            displayedKeys = sourceKeys.filter { SSHKeyItem.fuzzyMatch(query: searchText, in: $0.name) }
        }
    }

    /// Refreshes `isSSHDirectoryRevealable` for the current workspace path.
    /// Called at init, on workspace changes, and after every load, so the
    /// sidebar's reveal button reflects the directory state without stat'ing
    /// the path in every body evaluation. An external mid-session deletion
    /// is picked up at the next load (Refresh) — the reveal actions guard
    /// on the same flag, so the stale-true case is a no-op in Finder.
    func recomputeSSHDirectoryRevealability() {
        isSSHDirectoryRevealable = Self.isRevealableDirectory(sshDirectoryPath)
    }

    nonisolated private static func isRevealableDirectory(_ path: String) -> Bool {
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(path)
        var isDirectory: ObjCBool = false

        guard FileManager.default.fileExists(atPath: normalizedPath, isDirectory: &isDirectory) else {
            return false
        }

        return isDirectory.boolValue
    }

    var keyScanOptions: SSHKeyScanOptions {
        SSHKeyScanOptions(
            includesSubfolders: includeSubfolders,
            scope: subfolderScope,
            selectedSubfolders: selectedSubfolders
        )
    }

    var selectedKey: SSHKeyItem? {
        displayedKeys.first { $0.id == selectedKeyID }
    }

    /// Selected-item action gating, shared by the menu bar commands and the
    /// detail actions (HIG H1: every context-menu/detail action also lives
    /// in the menu bar, with identical enable states). Pure functions of
    /// the selection, so they are unit-testable; read-only gating rides on
    /// `isReadOnlyModeEnabled` separately at each entry point.
    var hasSelectedKey: Bool {
        selectedKey != nil
    }

    var canCopySelectedPublicKey: Bool {
        selectedKey?.publicKeyPath != nil
    }

    var canCopySelectedPrivateKey: Bool {
        selectedKey?.privateKeyPath != nil
    }

    /// Editing the comment rewrites the public key file, so it requires one.
    var canEditSelectedKeyComment: Bool {
        selectedKey?.publicKeyPath != nil
    }

    /// Changing or adding a passphrase rewrites the private key file.
    var canChangeSelectedKeyPassphrase: Bool {
        selectedKey?.privateKeyPath != nil
    }

    /// Which passphrase sheet a key presents: one with an existing
    /// passphrase changes it, one without adds it. The returned case
    /// captures the key (PR #17 review round 8 F1).
    func keyDetailSheetForPassphrase(for key: SSHKeyItem) -> SSHKeyDetailSheet {
        key.isPassphraseProtected ? .changePassphrase(key) : .addPassphrase(key)
    }

    /// True while any sheet is presented. macOS sheets do not block the
    /// menu bar, so the menu's sheet-OPENING commands gate on this (ghost-
    /// sheet hole, PR #17 review round 8 F1): presenting a second sheet
    /// over an open one would queue a morph instead of doing nothing.
    var hasActiveSheet: Bool {
        activeKeySheet != nil || activeKeyDetailSheet != nil || activeConfigSheet != nil
    }

    var hasSelectedConfigEntry: Bool {
        selectedConfigEntry != nil
    }

    var recentKeys: [SSHKeyItem] {
        (keys + otherKeys)
            .sortedBy(.createdDescending)
            .prefix(10)
            .map { $0 }
    }

    /// Filtered and sorted keys currently displayed in the keys sidebar.
    /// Cached derived value: recomputed by `recomputeDisplayedKeys()` at
    /// every mutation of its inputs (`keys`, `otherKeys`,
    /// `selectedKeyList`, `searchText`) so body evaluation never re-sorts
    /// per read. DidSet hooks on the inputs keep the cache correct from
    /// every write site, including the model extensions.
    private(set) var displayedKeys: [SSHKeyItem] = []

    var displayedConfigEntries: [SSHConfigEntry] {
        if configSearchText.isEmpty {
            return configEntries
        }

        return configEntries.filter { SSHConfigEntry.fuzzyMatches(query: configSearchText, in: $0) }
    }

    var selectedConfigEntry: SSHConfigEntry? {
        displayedConfigEntries.first { $0.id == selectedConfigEntryID }
    }

    var availableIdentityFileOptions: [SSHConfigIdentityFileOption] {
        SSHConfigIdentityFileCatalog.options(
            keys: keys,
            otherKeys: otherKeys,
            homeDirectoryPath: FileManager.default.homeDirectoryForCurrentUser.path
        )
    }

    /// Whether the SSH workspace directory currently exists on disk — a
    /// cached flag (see `recomputeSSHDirectoryRevealability`) instead of a
    /// per-render stat.
    private(set) var isSSHDirectoryRevealable = false
}

/// Key-area sheet presented at the keys area root.
enum SSHKeysSheet: String, Identifiable {
    case generateKey

    var id: String {
        rawValue
    }
}

/// Config-area sheets presented at the config area root.
enum SSHConfigSheet: Identifiable {
    case add
    case edit(SSHConfigEntry)
    case delete(SSHConfigEntry)

    var id: String {
        switch self {
        case .add:
            return "add"
        case .edit(let entry):
            return "edit:\(entry.id)"
        case .delete(let entry):
            return "delete:\(entry.id)"
        }
    }
}

/// Key-detail sheets presented at the keys area root.
/// Key-detail sheet presented at the shell level. The case CAPTURES its
/// target key (the config-side pattern, PR #17 review round 8 F1): macOS
/// sheets do not block the menu bar, and the Keys-menu filter toggles can
/// move or empty the live selection while a sheet is open — a sheet whose
/// action re-resolved `selectedKey` would silently retarget onto whatever
/// the filter moved the selection to (open Delete for A, switch filter,
/// confirm — the wrong key dies) or no-op entirely. Every sheet action
/// calls the model's captured-key operation (`deleteKey`, `renameKey`, …),
/// so the presented key is the acted-on key regardless of mid-sheet
/// selection changes.
enum SSHKeyDetailSheet: Identifiable {
    case editComment(SSHKeyItem)
    case changePassphrase(SSHKeyItem)
    case addPassphrase(SSHKeyItem)
    case rename(SSHKeyItem)
    case duplicate(SSHKeyItem)
    case delete(SSHKeyItem)

    var id: String {
        "\(name)-\(key.id)"
    }

    var key: SSHKeyItem {
        switch self {
        case .editComment(let key), .changePassphrase(let key), .addPassphrase(let key),
             .rename(let key), .duplicate(let key), .delete(let key):
            return key
        }
    }

    private var name: String {
        switch self {
        case .editComment: return "editComment"
        case .changePassphrase: return "changePassphrase"
        case .addPassphrase: return "addPassphrase"
        case .rename: return "rename"
        case .duplicate: return "duplicate"
        case .delete: return "delete"
        }
    }
}
