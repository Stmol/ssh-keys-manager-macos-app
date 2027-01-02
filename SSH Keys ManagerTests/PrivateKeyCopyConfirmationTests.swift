import AppKit
import XCTest
@testable import SSH_Keys_Manager

@MainActor
final class PrivateKeyCopyConfirmationTests: XCTestCase {
    func testLocalizedCancelKeepsEscapeAndCopyKeepsReturn() throws {
        for language in ["ru", "zh-Hans"] {
            var resource: LocalizedStringResource = "Cancel"
            resource.locale = Locale(identifier: language)
            let title = String(localized: resource)
            XCTAssertNotEqual(title, "Cancel")
            let alert = NSAlertPrivateKeyCopyConfirmer.makeAlert(keyName: "id_ed25519", cancelTitle: title)
            let cancel = try XCTUnwrap(alert.buttons.last)

            XCTAssertEqual(alert.buttons.first?.keyEquivalent, "\r")
            XCTAssertEqual(cancel.title, title)
            XCTAssertEqual(cancel.keyEquivalent, "\u{1B}")
            XCTAssertEqual(cancel.keyEquivalentModifierMask, [])
        }
    }

    func testCancelledPrivateKeyCopyLeavesPasteboardUntouched() async throws {
        let pasteboard = try makePasteboard()
        pasteboard.setString("existing value", forType: .string)
        let confirmer = RecordingPrivateKeyCopyConfirmer(result: false)
        let model = try makeModel(pasteboard: pasteboard, confirmer: confirmer)

        await model.copyPrivateKey(for: makeKeyItem())

        XCTAssertEqual(pasteboard.string(forType: .string), "existing value")
        XCTAssertNil(model.notification)
        XCTAssertEqual(confirmer.requestedKeyNames, ["id_ed25519"])
    }

    func testReadFailureKeepsKeysVisibleAndOmitsUnderlyingError() async throws {
        let pasteboard = try makePasteboard()
        let model = try makeModel(
            pasteboard: pasteboard,
            confirmer: RecordingPrivateKeyCopyConfirmer(result: true),
            storage: TestSSHKeyStorage(failRead: true)
        )
        let key = makeKeyItem()
        model.keys = [key]
        model.selectedKeyID = key.id

        await model.copySelectedPrivateKey()

        XCTAssertNil(model.keyErrorMessage)
        XCTAssertEqual(model.displayedKeys.map(\.id), [key.id])
        XCTAssertEqual(model.selectedKeyID, key.id)
        XCTAssertNil(pasteboard.string(forType: .string))
        XCTAssertEqual(model.notification?.kind, .danger)
        XCTAssertEqual(model.notification?.message, L10n.text("Couldn’t read the private key. Check the file and its permissions."))
    }

    func testStatusMenuGetsCopyResultWithoutPublishingWindowBanner() async throws {
        let model = try makeModel(
            pasteboard: makePasteboard(),
            confirmer: RecordingPrivateKeyCopyConfirmer(result: false)
        )
        let key = makeKeyItem()

        let publicResult = await model.publicKeyCopyResult(for: key)
        let cancelled = await model.privateKeyCopyResult(for: key)

        XCTAssertEqual(publicResult.kind, .success)
        XCTAssertNil(cancelled)
        XCTAssertNil(model.notification)
    }

    func testConfirmedPrivateKeyCopyWritesPasteboard() async throws {
        let pasteboard = try makePasteboard()
        let confirmer = RecordingPrivateKeyCopyConfirmer(result: true)
        let model = try makeModel(pasteboard: pasteboard, confirmer: confirmer)

        await model.copyPrivateKey(for: makeKeyItem())

        XCTAssertEqual(pasteboard.string(forType: .string), TestSSHKeyStorage.privateKeyContents)
        XCTAssertEqual(model.notification?.message, L10n.text("Private key copied - clearing in \(60)s"))
        XCTAssertEqual(confirmer.requestedKeyNames, ["id_ed25519"])
    }

    func testFailedPrivateKeyWriteReportsClipboardError() async throws {
        let confirmer = RecordingPrivateKeyCopyConfirmer(result: true)
        let model = try makeModel(pasteboard: TestKeyPasteboard(writeSucceeds: false), confirmer: confirmer)

        await model.copyPrivateKey(for: makeKeyItem())

        XCTAssertEqual(model.notification?.kind, .danger)
        XCTAssertEqual(model.notification?.message, L10n.text("Couldn’t copy the private key to the clipboard. Try again."))
    }

    func testDisabledPreferenceBypassesConfirmerAndCopiesPrivateKey() async throws {
        let pasteboard = try makePasteboard()
        let confirmer = RecordingPrivateKeyCopyConfirmer(result: false)
        let model = try makeModel(
            pasteboard: pasteboard,
            confirmer: confirmer,
            configurePreferences: { $0.setConfirmPrivateKeyCopy(false) }
        )

        await model.copyPrivateKey(for: makeKeyItem())

        XCTAssertEqual(pasteboard.string(forType: .string), TestSSHKeyStorage.privateKeyContents)
        XCTAssertTrue(confirmer.requestedKeyNames.isEmpty)
    }

    func testSessionSuppressionBypassesConfirmerWithinSameAppModelLifetime() async throws {
        let pasteboard = try makePasteboard()
        let confirmer = RecordingPrivateKeyCopyConfirmer(result: true, suppressAfterConfirm: true)
        let model = try makeModel(pasteboard: pasteboard, confirmer: confirmer)

        await model.copyPrivateKey(for: makeKeyItem(name: "first"))
        pasteboard.clearContents()
        await model.copyPrivateKey(for: makeKeyItem(name: "second"))

        XCTAssertEqual(pasteboard.string(forType: .string), TestSSHKeyStorage.privateKeyContents)
        XCTAssertEqual(confirmer.requestedKeyNames, ["first"])
    }

    func testTurningConfirmationBackOnRestoresPromptDuringSameSession() async throws {
        let pasteboard = try makePasteboard()
        let confirmer = RecordingPrivateKeyCopyConfirmer(result: true, suppressAfterConfirm: true)
        let model = try makeModel(pasteboard: pasteboard, confirmer: confirmer)

        await model.copyPrivateKey(for: makeKeyItem(name: "first"))
        XCTAssertFalse(model.confirmPrivateKeyCopy)
        XCTAssertTrue(model.preferences.confirmPrivateKeyCopy)

        model.confirmPrivateKeyCopy = true
        XCTAssertTrue(model.confirmPrivateKeyCopy)
        await model.copyPrivateKey(for: makeKeyItem(name: "second"))

        XCTAssertEqual(confirmer.requestedKeyNames, ["first", "second"])
    }

    func testConfirmPrivateKeyCopyDefaultsToTrueAndPersists() throws {
        let suiteName = "PrivateKeyCopyConfirmationTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        XCTAssertTrue(preferences.confirmPrivateKeyCopy)

        preferences.setConfirmPrivateKeyCopy(false)

        XCTAssertFalse(AppPreferences(userDefaults: userDefaults).confirmPrivateKeyCopy)
    }

    private func makeModel(
        pasteboard: any KeyPasteboard,
        confirmer: RecordingPrivateKeyCopyConfirmer,
        storage: TestSSHKeyStorage = TestSSHKeyStorage(),
        configurePreferences: (AppPreferences) -> Void = { _ in }
    ) throws -> AppModel {
        let suiteName = "PrivateKeyCopyConfirmationTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
        addTeardownBlock {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        preferences.setSSHDirectoryPath(directory.path)
        configurePreferences(preferences)

        return AppModel(
            dependencies: AppModelDependencies(
                keyStorage: storage,
                configStorage: TestSSHConfigStorage(),
                keyActions: SSHKeyFileActions(pasteboard: pasteboard),
                preferences: preferences,
                privateKeyCopyConfirmer: confirmer
            )
        )
    }

    private func makePasteboard() throws -> NSPasteboard {
        let pasteboard = try XCTUnwrap(NSPasteboard(name: NSPasteboard.Name("test-\(UUID().uuidString)")))
        pasteboard.clearContents()
        return pasteboard
    }

    private func makeKeyItem(name: String = "id_ed25519") -> SSHKeyItem {
        SSHKeyItem(
            id: "/tmp/\(name)",
            name: name,
            publicKeyPath: "/tmp/\(name).pub",
            privateKeyPath: "/tmp/\(name)",
            filePath: "/tmp/\(name)",
            kind: .completePair,
            type: "ED25519",
            fingerprint: "SHA256:test",
            comment: "",
            createdAt: Date(timeIntervalSince1970: 0),
            isPassphraseProtected: false
        )
    }
}

@MainActor
private final class RecordingPrivateKeyCopyConfirmer: PrivateKeyCopyConfirming {
    private let result: Bool
    private let suppressAfterConfirm: Bool
    private(set) var requestedKeyNames: [String] = []
    private(set) var suppressConfirmationUntilAppRestarts = false

    init(result: Bool, suppressAfterConfirm: Bool = false) {
        self.result = result
        self.suppressAfterConfirm = suppressAfterConfirm
    }

    func confirmCopy(keyName: String) -> Bool {
        requestedKeyNames.append(keyName)
        suppressConfirmationUntilAppRestarts = result && suppressAfterConfirm
        return result
    }
}

private struct TestSSHKeyStorage: SSHKeyStorageManaging {
    var failRead = false

    static let privateKeyContents = "-----BEGIN OPENSSH PRIVATE KEY-----\nprivate\n-----END OPENSSH PRIVATE KEY-----\n"

    func loadKeys(from directoryPath: String) async throws -> SSHKeyInventory {
        SSHKeyInventory(completePairs: [], otherKeys: [])
    }

    func publicKeyContents(for key: SSHKeyItem) async throws -> String {
        "test public key"
    }

    func privateKeyContents(for key: SSHKeyItem) async throws -> String {
        if failRead {
            throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: Self.privateKeyContents])
        }
        return Self.privateKeyContents
    }

    func delete(_ key: SSHKeyItem) async throws {
        XCTFail("delete should not be called")
    }

    func updateComment(for key: SSHKeyItem, comment: String) async throws {
        XCTFail("updateComment should not be called")
    }

    func changePassphrase(for key: SSHKeyItem, oldPassphrase: String, newPassphrase: String) async throws {
        XCTFail("changePassphrase should not be called")
    }

    func rename(_ key: SSHKeyItem, to newName: String) async throws -> SSHKeyRenameResult {
        XCTFail("rename should not be called")
        return SSHKeyRenameResult(keyID: "", pathReplacements: [:])
    }

    func duplicate(_ key: SSHKeyItem, to newName: String) async throws -> SSHKeyItem.ID {
        XCTFail("duplicate should not be called")
        return ""
    }

    func generateKey(
        _ request: SSHKeyGenerationRequest,
        in directoryPath: String,
        authorizeWrite: @MainActor @Sendable () throws -> Void
    ) async throws -> SSHKeyItem.ID {
        XCTFail("generateKey should not be called")
        return ""
    }

    func availableKeyName(for baseName: String, in directoryPath: String) async throws -> String {
        XCTFail("availableKeyName should not be called")
        return baseName
    }

    func existingKeyFileNames(in directoryPath: String) async throws -> Set<String> {
        XCTFail("existingKeyFileNames should not be called")
        return []
    }
}

private actor TestSSHConfigStorage: SSHConfigStorageManaging {
    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        []
    }

    func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        XCTFail("apply should not be called")
    }

    func createEmptyConfig(inDirectory directoryPath: String) async throws {
        XCTFail("createEmptyConfig should not be called")
    }
}
