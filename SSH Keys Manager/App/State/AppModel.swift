import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var selectedTab: AppTab = .keys
    /// Width of the shared sidebar, used for toolbar layout and restored
    /// when the split attaches to a window.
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
    /// `navigationSplitViewColumnWidth(ideal:)` and the guard.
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
    private(set) var sshKeygenPath: String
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
    var appAppearance: AppAppearance {
        didSet {
            preferences.setAppAppearance(appAppearance)
        }
    }
    /// Where the app is visible while it runs (Dock icon, menu bar extra,
    /// or both). One mode replaces the former "Show in Menu Bar" /
    /// "Minimize to Menu Bar" boolean pair; the presence coordinator is
    /// the only consumer that maps it to an activation policy and a
    /// status item.
    var appPresenceMode: AppPresenceMode {
        didSet {
            preferences.setAppPresenceMode(appPresenceMode)

            if oldValue != appPresenceMode {
                NotificationCenter.default.post(name: .appPresenceModeDidChange, object: nil)
            }
        }
    }
    private(set) var sshKeygenStatus: ExternalToolStatus
    private var isRefreshingSSHKeygen = false
    var pendingSSHKeygenSelection: (id: UUID, path: String)?
    var isCheckingSSHKeygen: Bool {
        isRefreshingSSHKeygen || pendingSSHKeygenSelection != nil
    }

    private var sshKeygenStatusRefreshGeneration = 0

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
    var isLoadingConfig = false
    // Resolve persistent errors in the current language without repeating the operation.
    var keyErrorDescription: (() -> String)?
    var configErrorDescription: (() -> String)?
    var keyErrorMessage: String? { keyErrorDescription?() }
    var configErrorMessage: String? { configErrorDescription?() }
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
    var isPrivateKeyCopyConfirmationSuppressed = false
    @ObservationIgnored var configHostCheckGeneration = 0
    @ObservationIgnored var configHostReachabilityTask: Task<Void, Never>?

    init(
        keys: [SSHKeyItem] = [],
        configEntries: [SSHConfigEntry] = [],
        keyStore: SSHKeyStore? = nil,
        dependencies: AppModelDependencies? = nil
    ) {
        let resolvedKeyStore = keyStore ?? SSHKeyStore(
            sshKeygenURL: URL(filePath: AppPreferences().sshKeygenPath)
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
        self.appAppearance = resolvedDependencies.preferences.appAppearance
        self.appPresenceMode = resolvedDependencies.preferences.appPresenceMode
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

    func applyValidatedSSHKeygenStatus(_ status: ExternalToolStatus) {
        // A newly validated choice supersedes earlier probes even for the same path.
        sshKeygenStatusRefreshGeneration += 1
        isRefreshingSSHKeygen = false
        sshKeygenPath = status.path
        sshKeygenStatus = status
    }

    /// Refreshes the full (probed) ssh-keygen status off the main thread.
    /// The probe launches ssh-keygen twice, so it must never run
    /// synchronously on MainActor. Choose and Reset publish their own
    /// validated status without starting another refresh, so check both
    /// the generation and the selected path.
    @discardableResult
    func refreshSSHKeygenStatus() -> Task<Void, Never> {
        // A refresh supersedes a pending check of the same executable only.
        if pendingSSHKeygenSelection?.path == sshKeygenPath {
            pendingSSHKeygenSelection = nil
        }
        isRefreshingSSHKeygen = true
        let validator = externalToolValidator
        let path = sshKeygenPath
        sshKeygenStatusRefreshGeneration += 1
        let generation = sshKeygenStatusRefreshGeneration

        return Task {
            let status = await validator.status(for: .sshKeygen, path: path)
            guard generation == sshKeygenStatusRefreshGeneration, path == sshKeygenPath else {
                return
            }
            isRefreshingSSHKeygen = false
            sshKeygenStatus = status
        }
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
        selectedKey?.publicKeyLine != nil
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
