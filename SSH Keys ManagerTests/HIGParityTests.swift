import XCTest
@testable import SSH_Keys_Manager

/// HIG parity round (2026-12-09): unit coverage for the newly testable
/// logic — the menu-bar selected-item action gating on the model (H1: the
/// menu commands use these properties, so the enable semantics are frozen
/// here) and the sidebar empty-state content selection (M2).
final class HIGParityTests: XCTestCase {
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
        XCTAssertNil(model.selectedKeyDetailSheetForPassphrase)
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
        XCTAssertEqual(protectedModel.selectedKeyDetailSheetForPassphrase, .changePassphrase)

        let unprotectedModel = AppModel(keys: [unprotectedKey])
        unprotectedModel.selectedKeyID = unprotectedKey.id
        XCTAssertEqual(unprotectedModel.selectedKeyDetailSheetForPassphrase, .addPassphrase)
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

        XCTAssertEqual(content.title, "No SSH Keys Yet")
        XCTAssertEqual(content.primaryAction?.title, "Generate New Key")
        // Generating creates new files, so the call to action never gates on
        // read-only mode.
        XCTAssertEqual(content.primaryAction?.isEnabled, true)
    }

    func testKeysSidebarEmptyStateShowsFilterHintWhenKeysExist() {
        let content = SSHKeysSidebarEmptyState.content(totalKeyCount: 3, onGenerateKey: {})

        XCTAssertEqual(content.title, "No Matching Keys")
        XCTAssertNil(content.primaryAction)
    }

    func testConfigSidebarEmptyStateInvitesAddHostWhenConfigIsEmpty() {
        let enabledContent = SSHConfigSidebarEmptyState.content(
            totalHostCount: 0,
            canAddHost: true,
            onAddHost: {}
        )

        XCTAssertEqual(enabledContent.title, "No Hosts Yet")
        XCTAssertEqual(enabledContent.primaryAction?.title, "Add Host Entry…")
        XCTAssertEqual(enabledContent.primaryAction?.isEnabled, true)

        // Adding a host writes to the existing config file: in read-only
        // mode the call to action stays visible but disabled.
        let readOnlyContent = SSHConfigSidebarEmptyState.content(
            totalHostCount: 0,
            canAddHost: false,
            onAddHost: {}
        )

        XCTAssertEqual(readOnlyContent.title, "No Hosts Yet")
        XCTAssertEqual(readOnlyContent.primaryAction?.isEnabled, false)
    }

    func testConfigSidebarEmptyStateShowsFilterHintWhenHostsExist() {
        let content = SSHConfigSidebarEmptyState.content(
            totalHostCount: 2,
            canAddHost: true,
            onAddHost: {}
        )

        XCTAssertEqual(content.title, "No Matching Hosts")
        XCTAssertNil(content.primaryAction)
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

    // MARK: D2 (PR #17 review round 3) — the cross-tab width-sync decision

    /// `needsSync` is the pure decision shared by the pre-layout attach
    /// heal and the settled sync pass, so the never-fight-a-drag and
    /// tolerance semantics are frozen here (the AppKit timing around them
    /// is live-verified in the PR instead).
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
        // A held (left) mouse button means a divider drag is in flight:
        // the other split's width is the shared width already (the drag
        // feeds the model live), so there is nothing to write — and the
        // guard must not fight the drag on the dragged split either.
        XCTAssertFalse(SidebarCollapseGuard.needsSync(
            currentWidth: 200, sharedWidth: 320, isLeftMouseButtonDown: true
        ))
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
}
