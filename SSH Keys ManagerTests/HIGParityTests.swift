import AppKit
import XCTest
@testable import SSH_Keys_Manager

/// HIG parity round (2026-12-09): unit coverage for the newly testable
/// logic — the menu-bar selected-item action gating on the model (H1: the
/// menu commands use these properties, so the enable semantics are frozen
/// here) and the sidebar empty-state content selection (M2).
final class HIGParityTests: XCTestCase {
    @MainActor
    func testClosedMenuRefreshIgnoresTitlesAndUnrelatedShortcuts() {
        let main = NSMenu()
        let delegate = MenuUpdateRecorder()
        func addMenu(_ title: String, modifiers: NSEvent.ModifierFlags) -> NSMenu {
            let menu = NSMenu(title: title)
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            menu.addItem(withTitle: "Refresh", action: nil, keyEquivalent: "r").keyEquivalentModifierMask = modifiers
            menu.delegate = delegate
            return menu
        }

        let keys = addMenu("Old key menu", modifiers: .command)
        let config = addMenu("Old config menu", modifiers: .command)
        let unrelated = addMenu("Config", modifiers: [.command, .shift])
        let item = unrelated.addItem(withTitle: "Add Host Entry…", action: nil, keyEquivalent: "")
        item.isEnabled = false

        ReadOnlyMenuValidation.refreshCommands(in: main)

        XCTAssertEqual(delegate.updated, [keys, config])
        XCTAssertFalse(item.isEnabled)
    }

    // MARK: H1 — selected-key action gating

    @MainActor
    func testSelectedKeyActionGatingWithoutSelection() {
        let model = AppModel(keys: [makeKeyItem(name: "id_ed25519")])
        model.selectedKeyID = nil

        XCTAssertFalse(model.hasSelectedKey)
        XCTAssertFalse(model.canCopySelectedPublicKey)
        XCTAssertFalse(model.canCopySelectedPrivateKey)
        XCTAssertFalse(model.canEditSelectedKeyComment)
        XCTAssertFalse(model.canChangeSelectedKeyPassphrase)
        XCTAssertFalse(model.hasSelectedConfigEntry)
    }

    @MainActor
    func testSelectedKeyActionGatingWithCompletePair() {
        let key = makeKeyItem(name: "id_ed25519", kind: .completePair)
        let model = AppModel(keys: [key])
        model.selectedKeyID = key.id

        XCTAssertTrue(model.hasSelectedKey)
        XCTAssertTrue(model.canCopySelectedPublicKey)
        XCTAssertTrue(model.canCopySelectedPrivateKey)
        XCTAssertTrue(model.canEditSelectedKeyComment)
        XCTAssertTrue(model.canChangeSelectedKeyPassphrase)
    }

    @MainActor
    func testSelectedKeyActionGatingWithPublicKeyOnly() {
        let key = makeKeyItem(name: "id_ed25519", kind: .publicKey)
        let model = AppModel(keys: [key])
        model.selectedKeyID = key.id

        XCTAssertTrue(model.hasSelectedKey)
        XCTAssertTrue(model.canCopySelectedPublicKey)
        XCTAssertFalse(model.canCopySelectedPrivateKey)
        XCTAssertTrue(model.canEditSelectedKeyComment)
        XCTAssertFalse(model.canChangeSelectedKeyPassphrase)
    }

    @MainActor
    func testSelectedKeyPassphraseSheetFollowsProtectionState() {
        let protectedKey = makeKeyItem(name: "id_ed25519", isPassphraseProtected: true)
        let unprotectedKey = makeKeyItem(name: "id_rsa", isPassphraseProtected: false)

        let protectedModel = AppModel(keys: [protectedKey])
        protectedModel.selectedKeyID = protectedKey.id
        guard case .changePassphrase(let captured) = protectedModel.keyDetailSheetForPassphrase(for: protectedKey) else {
            XCTFail("Expected the changePassphrase sheet for a protected key")
            return
        }
        XCTAssertEqual(captured.id, protectedKey.id)

        let unprotectedModel = AppModel(keys: [unprotectedKey])
        unprotectedModel.selectedKeyID = unprotectedKey.id
        guard case .addPassphrase(let capturedUnprotected) = unprotectedModel.keyDetailSheetForPassphrase(for: unprotectedKey) else {
            XCTFail("Expected the addPassphrase sheet for an unprotected key")
            return
        }
        XCTAssertEqual(capturedUnprotected.id, unprotectedKey.id)
    }

    @MainActor
    func testSelectedConfigEntryGating() {
        // The model auto-selects the first entry at init (matching the keys
        // list), so an empty config starts with no selection.
        let emptyModel = AppModel(configEntries: [])
        XCTAssertFalse(emptyModel.hasSelectedConfigEntry)

        let entry = SSHConfigEntry(
            id: "host-1",
            host: "example.com",
            lineNumber: 1,
            fields: [],
            sourceFingerprint: "SHA256:test"
        )
        let model = AppModel(configEntries: [entry])

        XCTAssertTrue(model.hasSelectedConfigEntry)
        XCTAssertEqual(model.selectedConfigEntry?.id, entry.id)
    }

    // MARK: M2 — sidebar empty-state content selection

    func testKeysSidebarEmptyStateInvitesGenerationWhenWorkspaceIsEmpty() {
        let content = SSHKeysSidebarEmptyState.content(totalKeyCount: 0, onGenerateKey: {})

        XCTAssertEqual(content.title, L10n.text("No SSH Keys Yet"))
        XCTAssertEqual(content.primaryAction?.title, L10n.text("Generate New Key"))
        // Generating creates new files, so the call to action never gates on
        // read-only mode.
        XCTAssertEqual(content.primaryAction?.isEnabled, true)
    }

    func testKeysSidebarEmptyStateShowsFilterHintWhenKeysExist() {
        let content = SSHKeysSidebarEmptyState.content(totalKeyCount: 3, onGenerateKey: {})

        XCTAssertEqual(content.title, L10n.text("No Matching Keys"))
        XCTAssertNil(content.primaryAction)
    }

    func testConfigSidebarEmptyStateInvitesAddHostWhenConfigIsEmpty() {
        let enabledContent = SSHConfigSidebarEmptyState.content(
            isConfigFileMissing: false,
            totalHostCount: 0,
            canAddHost: true,
            onAddHost: {}
        )

        XCTAssertEqual(enabledContent.title, L10n.text("No Hosts Yet"))
        XCTAssertEqual(enabledContent.primaryAction?.title, L10n.text("Add Host Entry…"))
        XCTAssertEqual(enabledContent.primaryAction?.isEnabled, true)

        // Adding a host writes to the existing config file: in read-only
        // mode the call to action stays visible but disabled.
        let readOnlyContent = SSHConfigSidebarEmptyState.content(
            isConfigFileMissing: false,
            totalHostCount: 0,
            canAddHost: false,
            onAddHost: {}
        )

        XCTAssertEqual(readOnlyContent.title, L10n.text("No Hosts Yet"))
        XCTAssertEqual(readOnlyContent.primaryAction?.isEnabled, false)
    }

    func testConfigSidebarEmptyStateShowsFilterHintWhenHostsExist() {
        let content = SSHConfigSidebarEmptyState.content(
            isConfigFileMissing: false,
            totalHostCount: 2,
            canAddHost: true,
            onAddHost: {}
        )

        XCTAssertEqual(content.title, L10n.text("No Matching Hosts"))
        XCTAssertNil(content.primaryAction)
    }

    /// The file-missing state is its own state (PR #17 review round 8 F3):
    /// the sidebar points at the detail pane's Create Config action instead
    /// of inviting an Add Host write that cannot succeed without the file.
    func testConfigSidebarEmptyStatePointsAtCreateConfigWhenFileIsMissing() {
        let content = SSHConfigSidebarEmptyState.content(
            isConfigFileMissing: true,
            totalHostCount: 0,
            canAddHost: false,
            onAddHost: {}
        )

        XCTAssertEqual(content.title, L10n.text("Config File Missing"))
        XCTAssertNil(content.primaryAction)
        XCTAssertTrue(content.message.contains(L10n.text("Create Config")))
    }

    // MARK: R2 (PR #17 review) — the All list filter

    @MainActor
    func testKeyListFilterDefaultsToAll() {
        let model = AppModel(keys: [makeKeyItem(name: "id_ed25519")])

        XCTAssertEqual(model.selectedKeyList, .all)
    }

    @MainActor
    func testAllKeyListFilterIncludesBothKinds() {
        let pair = makeKeyItem(name: "id_ed25519", kind: .completePair)
        let other = makeKeyItem(name: "authorized_keys", kind: .publicKey)
        let model = AppModel(keys: [pair])
        model.otherKeys = [other]

        model.selectedKeyList = .all

        XCTAssertEqual(
            Set(model.displayedKeys.map(\.name)),
            ["id_ed25519", "authorized_keys"]
        )
    }

    @MainActor
    func testAllKeyListFilterSearchesBothKinds() {
        let pair = makeKeyItem(name: "id_ed25519", kind: .completePair)
        let other = makeKeyItem(name: "authorized_keys", kind: .publicKey)
        let model = AppModel(keys: [pair])
        model.otherKeys = [other]
        model.selectedKeyList = .all

        // Both kinds are in the All list, so the search filters across
        // both.
        model.searchText = "authorized"
        XCTAssertEqual(Set(model.displayedKeys.map(\.name)), ["authorized_keys"])

        model.searchText = "ed25519"
        XCTAssertEqual(Set(model.displayedKeys.map(\.name)), ["id_ed25519"])
    }

    // MARK: Sidebar launch and attachment

    func testStartupHealStopsOnMeasuredSuccessBeforeFirstResizeNotification() {
        var heal = SidebarCollapseGuard.StartupHeal(deadline: .distantFuture)
        XCTAssertTrue(heal.shouldRestore(currentWidth: 200, isLeftMouseButtonDown: false))
        heal.observeWidth(200) // The bridge hasn't accepted the requested width yet.
        XCTAssertTrue(heal.shouldRestore(currentWidth: 200, isLeftMouseButtonDown: false))
        heal.observeWidth(320)

        // The first notification can already contain the user's narrower width.
        XCTAssertFalse(heal.shouldRestore(currentWidth: 260, isLeftMouseButtonDown: false))
        XCTAssertTrue(heal.shouldRestore(currentWidth: 144, isLeftMouseButtonDown: false))
    }

    func testQueuedDragCancelsPendingStartupHealEvenAfterMouseUp() {
        var heal = SidebarCollapseGuard.StartupHeal(deadline: .distantFuture)
        // A click elsewhere pauses retries without cancelling launch recovery.
        XCTAssertFalse(heal.shouldRestore(currentWidth: 200, isLeftMouseButtonDown: true))
        XCTAssertTrue(heal.shouldRestore(currentWidth: 200, isLeftMouseButtonDown: false))
        heal.observeWidth(200)
        XCTAssertFalse(heal.shouldRestore(currentWidth: 260, isLeftMouseButtonDown: false, isHandlingDrag: true))
        XCTAssertFalse(heal.shouldRestore(currentWidth: 260, isLeftMouseButtonDown: false))
    }

    func testNeedsSyncFalseWhenWidthsMatch() {
        XCTAssertFalse(SidebarCollapseGuard.needsSync(
            currentWidth: 320, sharedWidth: 320, isLeftMouseButtonDown: false
        ))
    }

    func testNeedsSyncTrueWhenWidthsDifferBeyondTolerance() {
        XCTAssertTrue(SidebarCollapseGuard.needsSync(
            currentWidth: 200, sharedWidth: 320, isLeftMouseButtonDown: false
        ))
        // A re-attaching tree can still report a zero pre-layout frame.
        XCTAssertTrue(SidebarCollapseGuard.needsSync(
            currentWidth: 0, sharedWidth: 320, isLeftMouseButtonDown: false
        ))
    }

    func testNeedsSyncFalseWithinTolerance() {
        XCTAssertFalse(SidebarCollapseGuard.needsSync(
            currentWidth: 320.3, sharedWidth: 320, isLeftMouseButtonDown: false
        ))
        XCTAssertTrue(SidebarCollapseGuard.needsSync(
            currentWidth: 320.6, sharedWidth: 320, isLeftMouseButtonDown: false
        ))
        // The tolerance is a parameter: a coarser tolerance swallows the
        // same difference.
        XCTAssertFalse(SidebarCollapseGuard.needsSync(
            currentWidth: 200, sharedWidth: 320, tolerance: 200, isLeftMouseButtonDown: false
        ))
    }

    func testNeedsSyncNeverFightsALiveDrag() {
        XCTAssertFalse(SidebarCollapseGuard.needsSync(
            currentWidth: 200, sharedWidth: 320, isLeftMouseButtonDown: true
        ))
    }

    // MARK: Round 8 F1 — a key-detail sheet acts on its CAPTURED key

    /// The sheet's case carries its target (the config-side pattern), so a
    /// mid-sheet filter change — which moves the LIVE selection — cannot
    /// retarget the sheet's operation onto a different key or swallow it
    /// (the captured key hidden by the new filter would make the
    /// selection-based op no-op). This drives the sheet action's exact
    /// call: the captured-key operation, independent of the selection.
    @MainActor
    func testKeyDetailSheetDeleteActsOnCapturedKeyAfterFilterChange() async throws {
        let pair = makeKeyItem(name: "id_ed25519", kind: .completePair)
        let otherFile = makeKeyItem(name: "authorized_keys", kind: .publicKey)
        let storage = RecordingDeleteKeySSHKeyStorage(
            inventory: SSHKeyInventory(completePairs: [pair], otherKeys: [otherFile])
        )
        let model = makeIsolatedModel(keyStorage: storage, keys: [pair])
        model.otherKeys = [otherFile]
        model.selectedKeyList = .all
        model.selectedKeyID = otherFile.id

        // A context click can target a different row. Opening another
        // sheet while Delete is active must preserve the original target.
        let actions = SSHKeyActions(model: model)
        actions.presentSheet(.delete(pair))
        actions.presentSheet(.rename(otherFile))
        XCTAssertEqual(model.selectedKeyID, pair.id)
        guard case .delete(let target) = model.activeKeyDetailSheet else {
            return XCTFail("The original Delete sheet should stay open")
        }
        XCTAssertEqual(target.id, pair.id)

        // The menu-bar filter toggle moves the LIVE selection to the other
        // file — and hides the captured pair — while the sheet stays open
        // (sheets do not block the menu).
        model.selectedKeyList = .otherKeys
        XCTAssertEqual(model.selectedKeyID, otherFile.id)
        XCTAssertEqual(model.activeKeyDetailSheet?.key.id, pair.id)

        // The sheet's action runs the CAPTURED-key operation (the
        // AppShellView action-closure pattern): the selection state above
        // must not change which key is deleted.
        guard let capturedKey = model.activeKeyDetailSheet?.key else {
            XCTFail("The sheet must carry its captured key")
            return
        }
        try await model.deleteKey(capturedKey)

        let deletedIDs = await storage.deletedKeyIDs
        XCTAssertEqual(deletedIDs, [pair.id])
        XCTAssertEqual(model.notification?.message, L10n.text("Deleted \(pair.name)"))
        // deletedIDs == [pair.id] already proves the other file survived:
        // the pre-fix live-selection resolution would have deleted it (or,
        // with the pair hidden by the filter, deleted nothing at all).
    }

    // MARK: Round 8 F2 — restoring the selection preserves the user's filter

    @MainActor
    func testRestoreSelectionKeepsAllFilterWhenTargetIsVisible() {
        let pair = makeKeyItem(name: "id_ed25519", kind: .completePair)
        let otherFile = makeKeyItem(name: "authorized_keys", kind: .publicKey)
        let model = AppModel(keys: [pair])
        model.otherKeys = [otherFile]
        model.selectedKeyList = .all

        // A freshly generated key lands under the user's current All
        // filter: the filter must NOT silently move.
        WorkspaceMutationRunner(model: model).restoreSelectedKey(pair.id)

        XCTAssertEqual(model.selectedKeyList, .all)
        XCTAssertEqual(model.selectedKeyID, pair.id)
    }

    @MainActor
    func testRestoreSelectionMovesToAllNeverCompletePairsWhenTargetIsHidden() {
        let pair = makeKeyItem(name: "id_ed25519", kind: .completePair)
        let otherFile = makeKeyItem(name: "authorized_keys", kind: .publicKey)
        let generatedPair = makeKeyItem(name: "id_generated", kind: .completePair)
        let model = AppModel(keys: [pair])
        model.otherKeys = [otherFile]
        model.selectedKeyList = .otherKeys
        // The inventory now contains the generated pair (the reload ran
        // before the restore), but the current filter hides it.
        model.keys = [pair, generatedPair]

        WorkspaceMutationRunner(model: model).restoreSelectedKey(generatedPair.id)

        // The filter moves to All — the owner's default — and selects the
        // generated key; never back to Complete Pairs (the pre-fix
        // silent flip, PR #17 review round 8 F2).
        XCTAssertEqual(model.selectedKeyList, .all)
        XCTAssertEqual(model.selectedKeyID, generatedPair.id)
    }

    // MARK: Round 9 G2 — a workspace switch dismisses presented sheets

    /// The sheets die with the workspace that spawned them: a captured-key
    /// sheet from the OLD workspace would act on paths invisible in the new
    /// one (and rename would rewrite the new workspace's config).
    @MainActor
    func testChangingWorkspaceDismissesPresentedSheets() async throws {
        let fileManager = FileManager.default
        let workspace = fileManager.temporaryDirectory
            .appendingPathComponent("hig-parity-ws-\(UUID().uuidString)")
        try fileManager.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: workspace)
        }

        let key = makeKeyItem(name: "id_ed25519")
        let model = makeIsolatedModel(
            keyStorage: RecordingDeleteKeySSHKeyStorage(
                inventory: SSHKeyInventory(completePairs: [key], otherKeys: [])
            ),
            keys: [key]
        )

        model.activeKeySheet = .generateKey
        model.activeKeyDetailSheet = .rename(key)
        model.activeConfigSheet = .add
        XCTAssertNotNil(model.activeKeySheet)
        XCTAssertNotNil(model.activeKeyDetailSheet)
        XCTAssertNotNil(model.activeConfigSheet)

        await model.changeSSHDirectory(to: workspace.path)

        XCTAssertNil(model.activeKeySheet)
        XCTAssertNil(model.activeKeyDetailSheet)
        XCTAssertNil(model.activeConfigSheet)
    }

    // MARK: Round 9 G3 — deleting a stale key fails loudly, not as success

    func testDeleteStaleKeyThrowsInsteadOfFakingSuccess() throws {
        let fileManager = FileManager.default
        let staleKey = makeKeyItem(name: "hig-parity-stale-key-\(UUID().uuidString)")
        // The captured item's files were removed outside the app.
        XCTAssertFalse(fileManager.fileExists(atPath: "/tmp/\(staleKey.name)"))
        XCTAssertFalse(fileManager.fileExists(atPath: "/tmp/\(staleKey.name).pub"))

        XCTAssertThrowsError(try SSHKeyStore().delete(staleKey)) { error in
            guard case SSHKeyStoreError.noKeyFilesToDelete = error else {
                XCTFail("Expected noKeyFilesToDelete, got \(error)")
                return
            }
        }
    }

    func testDeleteExistingKeyFilesSucceedsAndDeletesBoth() throws {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("hig-parity-del-\(UUID().uuidString)")
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: directory)
        }

        let key = makeKeyItem(name: "hig-parity-live-key")
        let privateKeyURL = URL(fileURLWithPath: "/tmp/hig-parity-live-key")
        let publicKeyURL = URL(fileURLWithPath: "/tmp/hig-parity-live-key.pub")
        try "private".write(to: privateKeyURL, atomically: true, encoding: .utf8)
        try "public".write(to: publicKeyURL, atomically: true, encoding: .utf8)
        defer {
            try? fileManager.removeItem(at: privateKeyURL)
            try? fileManager.removeItem(at: publicKeyURL)
        }

        try SSHKeyStore().delete(key)

        XCTAssertFalse(fileManager.fileExists(atPath: privateKeyURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: publicKeyURL.path))
    }

    // MARK: Fixtures

    private func makeKeyItem(
        name: String,
        kind: SSHKeyKind = .completePair,
        isPassphraseProtected: Bool = false
    ) -> SSHKeyItem {
        let privateKeyPath: String? = switch kind {
        case .completePair, .privateKey:
            "/tmp/\(name)"
        case .publicKey:
            nil
        }
        let publicKeyPath: String? = switch kind {
        case .completePair:
            "/tmp/\(name).pub"
        case .privateKey:
            nil
        case .publicKey:
            "/tmp/\(name)"
        }
        let filePath = privateKeyPath ?? publicKeyPath ?? "/tmp/\(name)"

        return SSHKeyItem(
            id: filePath,
            name: name,
            publicKeyPath: publicKeyPath,
            publicKeyLine: publicKeyPath == nil ? nil : "ssh-ed25519 test",
            privateKeyPath: privateKeyPath,
            filePath: filePath,
            kind: kind,
            type: "ED25519",
            fingerprint: "SHA256:test",
            comment: "test@example.com",
            createdAt: .now,
            isPassphraseProtected: isPassphraseProtected
        )
    }

    /// A model with an isolated preferences suite (no shared-defaults
    /// bleed into the owner's domain) and injectable key storage.
    @MainActor
    private func makeIsolatedModel(
        keyStorage: SSHKeyStorageManaging,
        keys: [SSHKeyItem]
    ) -> AppModel {
        let suiteName = "HIGParityTests-\(UUID().uuidString)"
        let userDefaults = UserDefaults(suiteName: suiteName)!
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath("/tmp/hig-parity-workspace")

        return AppModel(
            keys: keys,
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: FileManager.default)
            )
        )
    }
}

@MainActor
private final class MenuUpdateRecorder: NSObject, NSMenuDelegate {
    var updated: [NSMenu] = []

    func menuNeedsUpdate(_ menu: NSMenu) {
        updated.append(menu)
    }
}

/// Key storage that records every deletion and reports the inventory
/// minus the deleted keys on reload (the round 8 F1 captured-key test).
private actor RecordingDeleteKeySSHKeyStorage: SSHKeyStorageManaging {
    private(set) var deletedKeyIDs: [SSHKeyItem.ID] = []
    private let inventory: SSHKeyInventory

    init(inventory: SSHKeyInventory) {
        self.inventory = inventory
    }

    func loadKeys(from directoryPath: String) async throws -> SSHKeyInventory {
        let pairs = await inventory.completePairs
        let otherKeys = await inventory.otherKeys
        return SSHKeyInventory(
            completePairs: pairs.filter { !deletedKeyIDs.contains($0.id) },
            otherKeys: otherKeys.filter { !deletedKeyIDs.contains($0.id) }
        )
    }

    func delete(_ key: SSHKeyItem) async throws {
        deletedKeyIDs.append(key.id)
    }

    func publicKeyContents(for key: SSHKeyItem) async throws -> String {
        throw TestError.unsupportedOperation
    }

    func privateKeyContents(for key: SSHKeyItem) async throws -> String {
        throw TestError.unsupportedOperation
    }

    func updateComment(for key: SSHKeyItem, comment: String) async throws {
        throw TestError.unsupportedOperation
    }

    func changePassphrase(for key: SSHKeyItem, oldPassphrase: String, newPassphrase: String) async throws {
        throw TestError.unsupportedOperation
    }

    func rename(_ key: SSHKeyItem, to newName: String) async throws -> SSHKeyRenameResult {
        throw TestError.unsupportedOperation
    }

    func duplicate(_ key: SSHKeyItem, to newName: String) async throws -> SSHKeyItem.ID {
        throw TestError.unsupportedOperation
    }

    func generateKey(
        _ request: SSHKeyGenerationRequest,
        in directoryPath: String,
        authorizeWrite: @MainActor @Sendable () throws -> Void
    ) async throws -> SSHKeyItem.ID {
        throw TestError.unsupportedOperation
    }

    func availableKeyName(for baseName: String, in directoryPath: String) async throws -> String {
        baseName
    }

    func existingKeyFileNames(in directoryPath: String) async throws -> Set<String> {
        []
    }

    func subfolderNames(in directoryPath: String) async throws -> [String] {
        []
    }
}

private enum TestError: Error {
    case unsupportedOperation
}
