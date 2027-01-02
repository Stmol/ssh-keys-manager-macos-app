import AppKit
import XCTest
@testable import SSH_Keys_Manager

final class SSHKeyStoreTests: XCTestCase {
    private var temporaryDirectories: [URL] = []
    private let fileManager = FileManager.default

    override func tearDownWithError() throws {
        for directory in temporaryDirectories {
            try? fileManager.removeItem(at: directory)
        }

        temporaryDirectories.removeAll()
        try super.tearDownWithError()
    }

    @MainActor
    func testReadOnlyCreateConfigPreservesDanglingSymlink() async throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        try fileManager.createSymbolicLink(atPath: config.path, withDestinationPath: "offline-config")
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setReadOnlyModeEnabled(true)
        let model = AppModel(dependencies: AppModelDependencies(
            keyStorage: RecordingSSHKeyStorage(),
            configStorage: SSHConfigStorage(),
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))

        await model.createEmptyConfigFile()

        XCTAssertNotNil(model.configErrorMessage)
        XCTAssertEqual(try fileManager.destinationOfSymbolicLink(atPath: config.path), "offline-config")
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appending(path: "offline-config").path))
    }

    @MainActor
    func testAddThroughConfigSymlinkPreservesTargetContentsAndBacksUpOriginalFile() async throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let target = directory.appending(path: "managed-config")
        let backup = configBackupURL(for: config, index: 1)
        let original = "Host old\n    User deploy\n"
        try Data(original.utf8).write(to: target)
        try fileManager.createSymbolicLink(atPath: config.path, withDestinationPath: target.lastPathComponent)

        try await SSHConfigStorage().apply(
            .add(.init(host: "new", properties: [])),
            inDirectory: directory.path, propertyIndentation: .default, backupLimit: 1
        )

        XCTAssertEqual(try fileManager.destinationOfSymbolicLink(atPath: config.path), target.lastPathComponent)
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), original)
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), original + "\nHost new\n")
        let entries = try SSHConfigParser.loadEntries(from: directory.path)
        XCTAssertEqual(entries.map(\.host), ["old", "new"])
        try SSHConfigWriter.deleteHost(try XCTUnwrap(entries.last), in: config)
        XCTAssertEqual(try fileManager.destinationOfSymbolicLink(atPath: config.path), target.lastPathComponent)
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), original)
    }

    func testRetargetedSymlinkRejectsStaleHostEvenForIdenticalContents() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let original = Data("Host old\n".utf8)
        for name in ["first", "second"] {
            try original.write(to: directory.appending(path: name))
        }
        try fileManager.createSymbolicLink(atPath: config.path, withDestinationPath: "first")
        let entry = try XCTUnwrap(SSHConfigParser.loadEntries(from: directory.path).first)
        try fileManager.removeItem(at: config)
        try fileManager.createSymbolicLink(atPath: config.path, withDestinationPath: "second")

        XCTAssertThrowsError(try SSHConfigWriter.deleteHost(entry, in: config)) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
        }
        XCTAssertEqual(try Data(contentsOf: config), original)
    }

    func testCreatingOrAppendingConfigNeverDiscardsUnreadableContents() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let invalidUTF8 = Data([0xff, 0x80])
        try invalidUTF8.write(to: config)

        try SSHConfigWriter.createEmptyConfig(inDirectory: directory.path)
        XCTAssertThrowsError(try SSHConfigWriter.appendHost(.init(host: "work", properties: []), to: config))
        XCTAssertEqual(try Data(contentsOf: config), invalidUTF8)
    }

    func testDeletePreflightsBothKeyPathsBeforeRemovingEither() throws {
        let directory = try makeTemporaryDirectory()
        let secret = directory.appending(path: "deploy")
        let publicKey = directory.appending(path: "deploy.pub")
        try writePrivateKey(to: secret)
        try writePublicKey(to: publicKey)
        let key = try completePair(named: "deploy", in: directory)
        let original = try Data(contentsOf: secret)
        try fileManager.removeItem(at: publicKey)
        try fileManager.createDirectory(at: publicKey, withIntermediateDirectories: false)
        let marker = publicKey.appending(path: "keep")
        try Data().write(to: marker)

        XCTAssertThrowsError(try SSHKeyStore().delete(key))
        XCTAssertEqual(try Data(contentsOf: secret), original)
        XCTAssertTrue(fileManager.fileExists(atPath: marker.path))
    }

    func testBackupRotationRejectsDirectoryBeforeRemovingOlderBackups() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let newest = configBackupURL(for: config, index: 1)
        let oldest = configBackupURL(for: config, index: 3)
        try Data("Host work\n".utf8).write(to: config)
        try Data("original".utf8).write(to: oldest)
        try fileManager.createDirectory(at: newest, withIntermediateDirectories: false)
        let marker = newest.appending(path: "keep")
        try Data().write(to: marker)

        XCTAssertThrowsError(try SSHConfigWriter.createBackupIfNeeded(for: config, limit: 2))
        XCTAssertEqual(try String(contentsOf: oldest, encoding: .utf8), "original")
        XCTAssertTrue(fileManager.fileExists(atPath: marker.path))
    }

    func testBackupRotationRejectsDanglingLinkAndPrivateKeyBeforeDiscardingHistory() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let first = configBackupURL(for: config, index: 1)
        let oldest = configBackupURL(for: config, index: 2)
        try Data("Host work\n".utf8).write(to: config)
        let history = Data("Host old\n".utf8)
        try history.write(to: oldest)
        try fileManager.createSymbolicLink(atPath: first.path, withDestinationPath: "offline")
        XCTAssertThrowsError(try SSHConfigWriter.createBackupIfNeeded(for: config, limit: 2))
        XCTAssertEqual(try fileManager.destinationOfSymbolicLink(atPath: first.path), "offline")
        XCTAssertEqual(try Data(contentsOf: oldest), history)

        try fileManager.removeItem(at: first)
        try writePrivateKey(to: first)
        let key = try Data(contentsOf: first)
        XCTAssertThrowsError(try SSHConfigWriter.createBackupIfNeeded(for: config, limit: 1))
        XCTAssertEqual(try Data(contentsOf: first), key)
        XCTAssertEqual(try Data(contentsOf: oldest), history)
    }

    @MainActor
    func testConfigNamesAreReservedForRenameDuplicateAndGeneration() async throws {
        let directory = try makeTemporaryDirectory()
        try writeCompletePair(named: "work", in: directory)
        let key = try completePair(named: "work", in: directory)
        let store = SSHKeyStore()
        let original = try Data(contentsOf: directory.appending(path: "work"))
        for name in ["config", "config.backup.1", "CONFIG.BACKUP.5"] {
            XCTAssertFalse(key.canUseReplacementName(name))
            XCTAssertThrowsError(try store.rename(key, to: name))
            XCTAssertThrowsError(try store.duplicate(key, to: name))
            let request = SSHKeyGenerationRequest(fileName: name, keyType: .ed25519, comment: "", passphrase: nil)
            do {
                _ = try await store.generateKey(request, in: directory.path)
                XCTFail("Accepted reserved name \(name)")
            } catch SSHKeyStoreError.invalidKeyName {}
            XCTAssertFalse(fileManager.fileExists(atPath: directory.appending(path: name).path))
        }
        XCTAssertEqual(try Data(contentsOf: directory.appending(path: "work")), original)
        XCTAssertTrue(key.canUseReplacementName("config-work"))
    }

    func testDocumentRejectsExternalReplacementAtSamePathBeforeBackup() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        try Data("Host work\n".utf8).write(to: config)
        var document = try SSHConfigDocument.load(from: config)
        try document.applyHostMutation(.add(.init(host: "added", properties: [])), propertyIndentation: .default)
        let external = Data("Host team\n".utf8)
        try external.write(to: config, options: .atomic)
        XCTAssertThrowsError(try document.write(propertyIndentation: .default, backupLimit: 1)) {
            XCTAssertEqual($0 as? SSHConfigWriterError, .hostBlockNotFound)
        }
        XCTAssertEqual(try Data(contentsOf: config), external)
        XCTAssertFalse(fileManager.fileExists(atPath: configBackupURL(for: config, index: 1).path))
    }

    func testUnrelatedRenameDoesNotReformatLinkedConfigOrRotateBackups() async throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let target = directory.appending(path: "managed")
        let original = Data("Host work\n  IdentityFile /unrelated\n".utf8)
        try original.write(to: target)
        try fileManager.createSymbolicLink(atPath: config.path, withDestinationPath: target.lastPathComponent)
        try await SSHConfigStorage().renameIdentityFileReferences(
            ["/old": "/new"], inDirectory: directory.path, propertyIndentation: .fourSpaces, backupLimit: 1
        )
        XCTAssertEqual(try Data(contentsOf: target), original)
        XCTAssertEqual(try fileManager.destinationOfSymbolicLink(atPath: config.path), "managed")
        XCTAssertFalse(fileManager.fileExists(atPath: configBackupURL(for: config, index: 1).path))
    }

    func testLoadKeysClassifiesCompletePairsStandaloneKeysAndIgnoresInvalidFiles() throws {
        let directory = try makeTemporaryDirectory()
        let pairedPrivateURL = directory.appendingPathComponent("id_ed25519")
        let pairedPublicURL = directory.appendingPathComponent("id_ed25519.pub")
        let standalonePublicURL = directory.appendingPathComponent("deploy.pub")
        let standalonePrivateURL = directory.appendingPathComponent("legacy_rsa")
        let invalidPublicURL = directory.appendingPathComponent("broken.pub")
        let unrelatedURL = directory.appendingPathComponent("notes.txt")

        try writePrivateKey(to: pairedPrivateURL)
        try writePublicKey(to: pairedPublicURL, comment: "work laptop")
        try writePublicKey(to: standalonePublicURL, type: "ssh-rsa", comment: "deploy key")
        try writePrivateKey(to: standalonePrivateURL, marker: "-----BEGIN RSA PRIVATE KEY-----")
        try "not a public key\n".write(to: invalidPublicURL, atomically: true, encoding: .utf8)
        try "plain notes\n".write(to: unrelatedURL, atomically: true, encoding: .utf8)

        let inventory = try SSHKeyStore().loadKeys(from: directory.path)

        XCTAssertEqual(inventory.completePairs.map(\.name), ["id_ed25519"])
        XCTAssertEqual(inventory.completePairs.first?.kind, .completePair)
        XCTAssertEqual(inventory.completePairs.first?.publicKeyPath, pairedPublicURL.path)
        XCTAssertEqual(inventory.completePairs.first?.privateKeyPath, pairedPrivateURL.path)
        XCTAssertEqual(Set(inventory.otherKeys.map(\.name)), ["deploy.pub", "legacy_rsa"])
        XCTAssertNil(inventory.otherKeys.first { $0.name == "broken.pub" })
        XCTAssertNil(inventory.otherKeys.first { $0.name == "notes.txt" })
    }

    @MainActor
    func testStandaloneKeysOnlyCopyAvailableMetadata() throws {
        let directory = try makeTemporaryDirectory()
        try writePrivateKey(to: directory.appendingPathComponent("private_only"))
        try writePublicKey(to: directory.appendingPathComponent("public_only.pub"))
        let keys = try SSHKeyStore().loadKeys(from: directory.path).otherKeys
        let privateKey = try XCTUnwrap(keys.first { $0.kind == .privateKey })
        let publicKey = try XCTUnwrap(keys.first { $0.kind == .publicKey })
        XCTAssertEqual(privateKey.passphraseStatus, L10n.text("no"))
        XCTAssertNil(publicKey.passphraseStatus)
        XCTAssertNil(privateKey.fingerprint)
        let fingerprint = try XCTUnwrap(publicKey.fingerprint)

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("existing", forType: .string)
        let model = try makeCopyModel(in: directory, pasteboard: pasteboard)
        model.otherKeys = keys
        model.selectedKeyList = .otherKeys
        model.selectedKeyID = privateKey.id
        XCTAssertEqual(model.selectedKey, privateKey)
        model.copyDetailValue(model.selectedKey?.fingerprint)
        XCTAssertEqual(pasteboard.string(forType: .string), "existing")
        XCTAssertNil(model.notification)

        SSHKeyActions(model: model).copyValue(publicKey.fingerprint)
        XCTAssertEqual(pasteboard.string(forType: .string), fingerprint)
        let notification = try XCTUnwrap(model.notification)
        XCTAssertEqual(notification.kind, .success)
        XCTAssertEqual(notification.message, L10n.text("Copied to clipboard"))

        SSHKeyActions(model: model).copyValue(publicKey.fingerprint)
        XCTAssertNotEqual(try XCTUnwrap(model.notification).id, notification.id)
    }

    func testLoadKeysDoesNotClassifyNonPrivateFileWithMatchingPublicKeyAsPair() throws {
        let directory = try makeTemporaryDirectory()
        let plainURL = directory.appendingPathComponent("not_a_key")
        let matchingPublicURL = directory.appendingPathComponent("not_a_key.pub")

        try "plain text\n".write(to: plainURL, atomically: true, encoding: .utf8)
        try writePublicKey(to: matchingPublicURL)

        let inventory = try SSHKeyStore().loadKeys(from: directory.path)

        XCTAssertTrue(inventory.completePairs.isEmpty)
        XCTAssertNil(inventory.otherKeys.first { $0.name == "not_a_key" })
        XCTAssertEqual(inventory.otherKeys.first?.name, "not_a_key.pub")
        XCTAssertEqual(inventory.otherKeys.first?.kind, .publicKey)
    }

    func testOnlyTheScannedPublicRecordIsDisplayedAndCopied() throws {
        let directory = try makeTemporaryDirectory()
        let publicURL = directory.appendingPathComponent("deploy.pub")
        let line = "ssh-ed25519 \(publicKeyData) deploy  key"
        let contents = "\(line)\r\n-----BEGIN OPENSSH PRIVATE KEY-----\nprivate-data\n"
        try contents.write(to: publicURL, atomically: true, encoding: .utf8)

        let store = SSHKeyStore()
        let key = try XCTUnwrap(store.loadKeys(from: directory.path).otherKeys.first)
        XCTAssertEqual(key.publicKeyLine, line)
        XCTAssertEqual(try store.publicKeyContents(for: key), line)
    }

    func testMislabeledPublicBlobCannotBePreviewedOrCopied() throws {
        let directory = try makeTemporaryDirectory()
        try writePublicKey(to: directory.appendingPathComponent("mismatch.pub"), type: "ssh-rsa")

        let store = SSHKeyStore()
        let key = try XCTUnwrap(store.loadKeys(from: directory.path).otherKeys.first)
        XCTAssertNil(key.publicKeyLine)
        XCTAssertThrowsError(try store.publicKeyContents(for: key))
    }

    @MainActor
    func testReplacedPublicFileLeavesPasteboardAndListIntactUntilRefresh() async throws {
        let directory = try makeTemporaryDirectory()
        try writeCompletePair(named: "work", in: directory)
        let store = SSHKeyStore()
        let key = try XCTUnwrap(store.loadKeys(from: directory.path).completePairs.first)
        XCTAssertEqual(key.publicKeyLine, "ssh-ed25519 \(publicKeyData) test@example.com")
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("existing", forType: .string)
        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: store),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(pasteboard: pasteboard)
            )
        )

        let publicURL = directory.appendingPathComponent("work.pub")
        try writePublicKey(to: publicURL, comment: "replaced")
        await model.copySelectedPublicKey()
        XCTAssertEqual(pasteboard.string(forType: .string), "existing")
        XCTAssertNil(model.keyErrorMessage)
        XCTAssertEqual(model.notification?.kind, .danger)

        model.keys = try store.loadKeys(from: directory.path).completePairs
        await model.copySelectedPublicKey()
        XCTAssertEqual(pasteboard.string(forType: .string), "ssh-ed25519 \(publicKeyData) replaced")

        try writePrivateKey(to: publicURL)
        await model.copySelectedPublicKey()
        XCTAssertEqual(pasteboard.string(forType: .string), "ssh-ed25519 \(publicKeyData) replaced")
        XCTAssertEqual(model.notification?.kind, .danger)
    }

    func testLoadKeysMarksEncryptedPrivateKeysAsPassphraseProtected() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("encrypted_rsa")
        let publicURL = directory.appendingPathComponent("encrypted_rsa.pub")

        try writePrivateKey(
            to: privateURL,
            marker: "-----BEGIN RSA PRIVATE KEY-----",
            body: """
            Proc-Type: 4,ENCRYPTED
            DEK-Info: AES-128-CBC,00000000000000000000000000000000

            private-key-data
            """
        )
        try writePublicKey(to: publicURL)

        let key = try completePair(named: "encrypted_rsa", in: directory)

        XCTAssertTrue(key.isPassphraseProtected)
        XCTAssertEqual(key.passphraseStatus, L10n.text("yes"))
    }

    func testLoadKeysWithAllSubfoldersIncludesNestedKeysAndQualifiesDisplayNames() throws {
        let directory = try makeTemporaryDirectory()
        let personalDirectory = directory.appendingPathComponent("personal", isDirectory: true)
        let workDirectory = directory.appendingPathComponent("work", isDirectory: true)
        try fileManager.createDirectory(at: personalDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)

        try writeCompletePair(named: "id_ed25519", in: directory)
        try writeCompletePair(named: "id_ed25519", in: personalDirectory)
        try writeCompletePair(named: "id_ed25519", in: workDirectory)

        let inventory = try SSHKeyStore().loadKeys(
            from: directory.path,
            scanOptions: SSHKeyScanOptions(
                includesSubfolders: true,
                scope: .allSubfolders,
                selectedSubfolders: []
            )
        )

        XCTAssertEqual(Set(inventory.completePairs.map(\.displayName)), [
            "id_ed25519",
            "personal/id_ed25519",
            "work/id_ed25519"
        ])

        let rootKey = inventory.completePairs.first { $0.displayName == "id_ed25519" }
        XCTAssertNil(rootKey?.relativeDirectory)
        let personalKey = inventory.completePairs.first { $0.displayName == "personal/id_ed25519" }
        XCTAssertEqual(personalKey?.name, "id_ed25519")
        XCTAssertEqual(personalKey?.relativeDirectory, "personal")
    }

    func testLoadKeysWithSelectedFoldersIncludesOnlyChosenSubfolders() throws {
        let directory = try makeTemporaryDirectory()
        let personalDirectory = directory.appendingPathComponent("personal", isDirectory: true)
        let workDirectory = directory.appendingPathComponent("work", isDirectory: true)
        try fileManager.createDirectory(at: personalDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)

        try writeCompletePair(named: "id_ed25519", in: directory)
        try writeCompletePair(named: "id_ed25519", in: personalDirectory)
        try writeCompletePair(named: "id_ed25519", in: workDirectory)

        let inventory = try SSHKeyStore().loadKeys(
            from: directory.path,
            scanOptions: SSHKeyScanOptions(
                includesSubfolders: true,
                scope: .selectedFolders,
                selectedSubfolders: ["personal"]
            )
        )

        XCTAssertEqual(Set(inventory.completePairs.map(\.displayName)), [
            "id_ed25519",
            "personal/id_ed25519"
        ])
    }

    func testLoadKeysScansSymlinkedSubfolderInsteadOfSilentlyOmittingIt() throws {
        let directory = try makeTemporaryDirectory()
        let externalDirectory = try makeTemporaryDirectory()
        try writeCompletePair(named: "id_ed25519", in: externalDirectory)
        try fileManager.createSymbolicLink(
            at: directory.appendingPathComponent("work", isDirectory: true),
            withDestinationURL: externalDirectory
        )

        let inventory = try SSHKeyStore().loadKeys(
            from: directory.path,
            scanOptions: SSHKeyScanOptions(
                includesSubfolders: true,
                scope: .allSubfolders,
                selectedSubfolders: []
            )
        )

        XCTAssertEqual(inventory.completePairs.map(\.displayName), ["work/id_ed25519"])
    }

    func testLoadKeysTerminatesWhenSubfolderSymlinkFormsCycle() throws {
        let directory = try makeTemporaryDirectory()
        let personalDirectory = directory.appendingPathComponent("personal", isDirectory: true)
        try fileManager.createDirectory(at: personalDirectory, withIntermediateDirectories: true)
        try writeCompletePair(named: "id_ed25519", in: personalDirectory)
        try fileManager.createSymbolicLink(
            at: personalDirectory.appendingPathComponent("loop", isDirectory: true),
            withDestinationURL: personalDirectory
        )

        let inventory = try SSHKeyStore().loadKeys(
            from: directory.path,
            scanOptions: SSHKeyScanOptions(
                includesSubfolders: true,
                scope: .allSubfolders,
                selectedSubfolders: []
            )
        )

        XCTAssertEqual(inventory.completePairs.map(\.displayName), ["personal/id_ed25519"])
    }

    func testFuzzyMatchReturnsTrueForExactMatch() {
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "id_ed25519", in: "id_ed25519"))
    }

    func testFuzzyMatchReturnsTrueForSubsequenceMatch() {
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "id25519", in: "id_ed25519"))
    }

    func testFuzzyMatchReturnsFalseForWrongOrder() {
        XCTAssertFalse(SSHKeyItem.fuzzyMatch(query: "eeid", in: "id_ed25519"))
    }

    func testFuzzyMatchIsCaseInsensitive() {
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "ID_ED25519", in: "id_ed25519"))
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "id_ed25519", in: "ID_ED25519"))
    }

    func testFuzzyMatchReturnsTrueForEmptyQuery() {
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "", in: "id_ed25519"))
    }

    func testFuzzyMatchReturnsFalseForNonMatchingQuery() {
        XCTAssertFalse(SSHKeyItem.fuzzyMatch(query: "xyz", in: "id_ed25519"))
    }

    func testFuzzyMatchesExtraCharactersInTextAreIgnored() {
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "abc", in: "aXbYc"))
    }

    @MainActor
    func testDisplayedKeysIsFilteredBySearchText() throws {
        let key1 = makeKeyItem(name: "id_ed25519")
        let key2 = makeKeyItem(name: "id_rsa")
        let key3 = makeKeyItem(name: "deploy_key")
        let model = AppModel(
            keys: [key1, key2, key3],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )

        model.searchText = "id"
        let names = model.displayedKeys.map(\.name)
        XCTAssertEqual(Set(names), ["id_ed25519", "id_rsa"])
    }

    @MainActor
    func testDisplayedKeysReturnsAllKeysWhenSearchTextIsEmpty() throws {
        let key1 = makeKeyItem(name: "id_ed25519")
        let key2 = makeKeyItem(name: "id_rsa")
        let model = AppModel(
            keys: [key1, key2],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )

        model.searchText = ""
        XCTAssertEqual(Set(model.displayedKeys.map(\.name)), ["id_ed25519", "id_rsa"])
    }

    @MainActor
    func testDisplayedKeysFiltersOtherKeysBySearchText() throws {
        let key1 = makeKeyItem(name: "github_deploy", kind: .privateKey)
        let key2 = makeKeyItem(name: "legacy_rsa", kind: .publicKey)
        let dependencies = AppModelDependencies(
            keyStorage: RecordingSSHKeyStorage(),
            configStorage: RecordingSSHConfigStorage(),
            keyActions: SSHKeyFileActions()
        )
        let model = AppModel(dependencies: dependencies)
        model.otherKeys = [key1, key2]
        model.selectedKeyList = .otherKeys

        model.searchText = "legacy"
        XCTAssertEqual(model.displayedKeys.map(\.name), ["legacy_rsa"])
    }

    @MainActor
    func testDisplayedKeysDoesNotFilterByComment() throws {
        let key1 = SSHKeyItem(
            id: "/tmp/key_a",
            name: "key_a",
            publicKeyPath: nil,
            privateKeyPath: "/tmp/key_a",
            filePath: "/tmp/key_a",
            kind: .privateKey,
            type: "ED25519",
            fingerprint: "SHA256:a",
            comment: "secret_comment",
            createdAt: .now,
            isPassphraseProtected: false
        )
        let dependencies = AppModelDependencies(
            keyStorage: RecordingSSHKeyStorage(),
            configStorage: RecordingSSHConfigStorage(),
            keyActions: SSHKeyFileActions()
        )
        let model = AppModel(dependencies: dependencies)
        model.otherKeys = [key1]
        model.selectedKeyList = .otherKeys

        model.searchText = "secret_comment"
        XCTAssertTrue(model.displayedKeys.isEmpty)
    }

    func testFuzzyMatchRespectsCharacterOrderAcrossRepeatedCharacters() {
        XCTAssertTrue(SSHKeyItem.fuzzyMatch(query: "aba", in: "abba"))
        XCTAssertFalse(SSHKeyItem.fuzzyMatch(query: "aba", in: "ba"))
    }

    func testConfigFuzzyMatchByHostNameReturnsTrue() {
        let entry = makeSearchableConfigEntry(hostName: "prod.example.com", host: "prod", identityFile: nil, user: nil)
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "example", in: entry))
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "prod", in: entry))
    }

    func testConfigFuzzyMatchByHostReturnsTrueWhenHostNameDoesNotMatch() {
        let entry = makeSearchableConfigEntry(hostName: "10.0.0.1", host: "production", identityFile: nil, user: nil)
        XCTAssertFalse(SSHConfigEntry.fuzzyMatches(query: "example", in: entry))
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "product", in: entry))
    }

    func testConfigFuzzyMatchByIdentityFileReturnsTrue() {
        let entry = makeSearchableConfigEntry(hostName: "example.com", host: "web", identityFile: "~/.ssh/id_ed25519", user: nil)
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "ed25519", in: entry))
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "id_ed25519", in: entry))
    }

    func testConfigFuzzyMatchByUserReturnsTrue() {
        let entry = makeSearchableConfigEntry(hostName: "example.com", host: "web", identityFile: nil, user: "deploy")
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "deploy", in: entry))
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "depl", in: entry))
    }

    func testConfigFuzzyMatchReturnsFalseForNonMatchingQuery() {
        let entry = makeSearchableConfigEntry(hostName: "example.com", host: "web", identityFile: "~/.ssh/id_rsa", user: "admin")
        XCTAssertFalse(SSHConfigEntry.fuzzyMatches(query: "xyz", in: entry))
        XCTAssertFalse(SSHConfigEntry.fuzzyMatches(query: "prod_rsa", in: entry))
    }

    func testConfigFuzzyMatchReturnsTrueForEmptyQuery() {
        let entry = makeSearchableConfigEntry(hostName: "example.com", host: "web", identityFile: nil, user: nil)
        XCTAssertTrue(SSHConfigEntry.fuzzyMatches(query: "", in: entry))
    }

    @MainActor
    func testReachabilityResolverUsesHostNameAndPort() {
        let entry = makeSearchableConfigEntry(
            hostName: "prod.example.com",
            host: "prod",
            identityFile: nil,
            user: nil,
            port: "2222"
        )

        let resolution = SSHHostReachabilityResolver.resolveTarget(for: entry)

        XCTAssertEqual(
            resolution,
            .target(SSHHostReachabilityTarget(host: "prod.example.com", port: 2222))
        )
    }

    @MainActor
    func testReachabilityResolverFallsBackToHostAndDefaultPort() {
        let entry = SSHConfigEntry(
            id: "/tmp/config:1:web",
            host: "web",
            fields: [
                SSHConfigField(id: "1:host", name: "Host", value: "web", normalizedName: "host")
            ],
            sourceFingerprint: "web"
        )

        let resolution = SSHHostReachabilityResolver.resolveTarget(for: entry)

        XCTAssertEqual(resolution, .target(SSHHostReachabilityTarget(host: "web", port: 22)))
    }

    @MainActor
    func testReachabilityResolverSkipsWildcardHostPatterns() {
        let entry = makeSearchableConfigEntry(hostName: "prod.example.com", host: "*.corp", identityFile: nil, user: nil)

        let resolution = SSHHostReachabilityResolver.resolveTarget(for: entry)

        XCTAssertEqual(resolution, .unsupported)
    }

    @MainActor
    func testReachabilityResolverSkipsMultipleHostAliases() {
        let entry = makeSearchableConfigEntry(hostName: "prod.example.com", host: "prod staging", identityFile: nil, user: nil)

        let resolution = SSHHostReachabilityResolver.resolveTarget(for: entry)

        XCTAssertEqual(resolution, .unsupported)
    }

    @MainActor
    func testReachabilityResolverSkipsTemplateHostName() {
        let entry = makeSearchableConfigEntry(hostName: "%h.jump.example.com", host: "prod", identityFile: nil, user: nil)

        let resolution = SSHHostReachabilityResolver.resolveTarget(for: entry)

        XCTAssertEqual(resolution, .unsupported)
    }

    @MainActor
    func testReachabilityResolverSkipsExpandedUserSyntaxInHostName() {
        let entry = makeSearchableConfigEntry(hostName: "%r@bastion.example.com", host: "prod", identityFile: nil, user: nil)

        let resolution = SSHHostReachabilityResolver.resolveTarget(for: entry)

        XCTAssertEqual(resolution, .unsupported)
    }

    @MainActor
    func testReachabilityCheckerClassifiesDNSErrorAsUnreachable() {
        let result = SSHHostReachabilityChecker.classify(.dns(1))

        XCTAssertEqual(result, .unreachable)
    }

    @MainActor
    func testDisplayedConfigEntriesFiltersBySearchText() throws {
        let entry1 = makeSearchableConfigEntry(hostName: "prod.example.com", host: "production", identityFile: "~/.ssh/id_ed25519", user: "deploy")
        let entry2 = makeSearchableConfigEntry(hostName: "staging.example.com", host: "staging", identityFile: "~/.ssh/id_rsa", user: "admin")
        let model = AppModel(
            configEntries: [entry1, entry2],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )

        model.configSearchText = "prod"
        XCTAssertEqual(model.displayedConfigEntries.map(\.host), ["production"])
    }

    @MainActor
    func testDisplayedConfigEntriesReturnsAllWhenSearchTextIsEmpty() throws {
        let entry1 = makeSearchableConfigEntry(hostName: "prod.example.com", host: "production", identityFile: nil, user: nil)
        let entry2 = makeSearchableConfigEntry(hostName: "staging.example.com", host: "staging", identityFile: nil, user: nil)
        let model = AppModel(
            configEntries: [entry1, entry2],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )

        model.configSearchText = ""
        XCTAssertEqual(model.displayedConfigEntries.map(\.host).sorted(), ["production", "staging"])
    }

    @MainActor
    func testCheckConfigHostReachabilityUpdatesStatusesAndClearsLoadingFlag() async throws {
        let entry = makeSearchableConfigEntry(hostName: "prod.example.com", host: "prod", identityFile: nil, user: nil)
        let checker = RecordingSSHHostReachabilityChecker(
            resultsByHost: ["prod.example.com": .reachable],
            delaysByHost: ["prod.example.com": 50_000_000]
        )
        let model = AppModel(
            configEntries: [entry],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                hostReachabilityChecker: checker,
                keyActions: SSHKeyFileActions()
            )
        )

        model.checkConfigHostReachability()

        XCTAssertTrue(model.isCheckingConfigHosts)
        XCTAssertEqual(model.configHostStatuses[entry.id], .checking)

        try await waitUntil { @MainActor in
            !model.isCheckingConfigHosts
        }

        let checkedTargets = checker.checkedTargetsSnapshot()
        XCTAssertEqual(checkedTargets, [SSHHostReachabilityTarget(host: "prod.example.com", port: 22)])
        XCTAssertEqual(model.configHostStatuses[entry.id], .reachable)
    }

    @MainActor
    func testCheckConfigHostReachabilityDoesNotApplyStaleResults() async throws {
        let slowEntry = makeSearchableConfigEntry(hostName: "slow.example.com", host: "slow", identityFile: nil, user: nil)
        let fastEntry = makeSearchableConfigEntry(hostName: "fast.example.com", host: "fast", identityFile: nil, user: nil)
        let checker = RecordingSSHHostReachabilityChecker(
            resultsByHost: [
                "slow.example.com": .unreachable,
                "fast.example.com": .reachable
            ],
            delaysByHost: [
                "slow.example.com": 300_000_000,
                "fast.example.com": 10_000_000
            ]
        )
        let model = AppModel(
            configEntries: [slowEntry],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                hostReachabilityChecker: checker,
                keyActions: SSHKeyFileActions()
            )
        )

        model.checkConfigHostReachability()
        model.configEntries = [fastEntry]
        model.originalConfigEntries = [fastEntry]
        model.checkConfigHostReachability()

        try await waitUntil { @MainActor in
            !model.isCheckingConfigHosts
        }

        XCTAssertNil(model.configHostStatuses[slowEntry.id])
        XCTAssertEqual(model.configHostStatuses[fastEntry.id], .reachable)
    }

    @MainActor
    func testCheckConfigHostReachabilityShowsAggregatedBannerForErrors() async throws {
        let invalidPortEntry = makeSearchableConfigEntry(
            hostName: "bad-port.example.com",
            host: "bad-port",
            identityFile: nil,
            user: nil,
            port: "99999"
        )
        let runtimeErrorEntry = makeSearchableConfigEntry(
            hostName: "broken.example.com",
            host: "broken",
            identityFile: nil,
            user: nil
        )
        let checker = RecordingSSHHostReachabilityChecker(
            resultsByHost: ["broken.example.com": .error("dns failure")]
        )
        let model = AppModel(
            configEntries: [invalidPortEntry, runtimeErrorEntry],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                hostReachabilityChecker: checker,
                keyActions: SSHKeyFileActions()
            )
        )

        model.checkConfigHostReachability()

        try await waitUntil { @MainActor in
            !model.isCheckingConfigHosts
        }

        XCTAssertEqual(model.configHostStatuses[invalidPortEntry.id], .error)
        XCTAssertEqual(model.configHostStatuses[runtimeErrorEntry.id], .error)
        XCTAssertEqual(model.notification?.message, L10n.text("Could not fully check \(2) hosts"))
        XCTAssertEqual(model.notification?.kind, .warning)
    }

    @MainActor
    func testLoadConfigIfNeededAutoStartsReachabilityCheck() async throws {
        let entry = makeSearchableConfigEntry(hostName: "prod.example.com", host: "prod", identityFile: nil, user: nil)
        let directory = try makeTemporaryDirectory()
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directory.path)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(normalizedPath)
        let checker = RecordingSSHHostReachabilityChecker(
            resultsByHost: ["prod.example.com": .reachable]
        )
        let configStorage = RecordingSSHConfigStorage(entriesByPath: [normalizedPath: [entry]])
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: configStorage,
                hostReachabilityChecker: checker,
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        await model.loadConfigIfNeeded()

        try await waitUntil { @MainActor in
            !model.isCheckingConfigHosts
        }

        XCTAssertEqual(model.configHostStatuses[entry.id], .reachable)
        let checkedTargets = checker.checkedTargetsSnapshot()
        XCTAssertEqual(checkedTargets, [SSHHostReachabilityTarget(host: "prod.example.com", port: 22)])
    }

    @MainActor
    func testSelectedConfigEntryBecomesNilWhenSearchFiltersOutSelectedHost() throws {
        let entry1 = makeSearchableConfigEntry(hostName: "prod.example.com", host: "production", identityFile: nil, user: nil)
        let entry2 = makeSearchableConfigEntry(hostName: "staging.example.com", host: "staging", identityFile: nil, user: nil)
        let model = AppModel(
            configEntries: [entry1, entry2],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )

        model.selectedConfigEntryID = entry1.id
        XCTAssertEqual(model.selectedConfigEntry?.id, entry1.id)

        model.configSearchText = "staging"
        XCTAssertNil(model.selectedConfigEntry)
    }

    func testUpdateCommentRewritesPublicKeyCommentAndNormalizesWhitespace() throws {
        let directory = try makeTemporaryDirectory()
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePublicKey(to: publicURL, comment: "old comment")
        let key = try publicKey(named: "id_ed25519.pub", in: directory)

        try SSHKeyStore().updateComment(for: key, comment: "  new\ncomment  ")

        let contents = try String(contentsOf: publicURL, encoding: .utf8)
        XCTAssertEqual(contents, "ssh-ed25519 \(publicKeyData) new comment\n")
    }

    func testUpdateCommentWithBlankCommentRemovesExistingComment() throws {
        let directory = try makeTemporaryDirectory()
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePublicKey(to: publicURL, comment: "old comment")
        let key = try publicKey(named: "id_ed25519.pub", in: directory)

        try SSHKeyStore().updateComment(for: key, comment: " \n ")

        let contents = try String(contentsOf: publicURL, encoding: .utf8)
        XCTAssertEqual(contents, "ssh-ed25519 \(publicKeyData)\n")
    }

    func testSSHConfigWriterRendersHostBlockWithDefaultFourSpaceIndentation() throws {
        let request = SSHConfigHostSaveRequest(
            host: " production ",
            properties: [
                .init(name: "HostName", value: " 192.168.1.10 "),
                .init(name: "User", value: "deploy"),
                .init(name: "Port", value: "2222"),
                .init(name: "IdentityFile", value: "~/.ssh/id_ed25519")
            ]
        )

        let entry = try SSHConfigWriter.renderedEntry(for: request)

        XCTAssertEqual(
            entry,
            """
            Host production
                HostName 192.168.1.10
                User deploy
                Port 2222
                IdentityFile ~/.ssh/id_ed25519

            """
        )
    }

    func testSSHConfigWriterRendersHostBlockWithTwoSpaceIndentation() throws {
        let request = SSHConfigHostSaveRequest(
            host: "production",
            properties: [
                .init(name: "HostName", value: "prod.example.com"),
                .init(name: "User", value: "deploy")
            ]
        )

        let entry = try SSHConfigWriter.renderedEntry(
            for: request,
            propertyIndentation: .twoSpaces
        )

        XCTAssertEqual(
            entry,
            """
            Host production
              HostName prod.example.com
              User deploy

            """
        )
    }

    func testSSHConfigWriterPreservesUserDefinedPropertyOrder() throws {
        let request = SSHConfigHostSaveRequest(
            host: "production",
            properties: [
                .init(name: "User", value: "deploy"),
                .init(name: "HostName", value: "prod.example.com"),
                .init(name: "IdentityFile", value: "~/.ssh/id_prod")
            ]
        )

        let entry = try SSHConfigWriter.renderedEntry(for: request)

        XCTAssertEqual(
            entry,
            """
            Host production
                User deploy
                HostName prod.example.com
                IdentityFile ~/.ssh/id_prod

            """
        )
    }

    func testSSHConfigWriterApplyNormalizesHostIndentationWithSelectedIndentation() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        try """
        Host first
            HostName first.example.com

        """.write(to: configURL, atomically: true, encoding: .utf8)
        let request = SSHConfigHostSaveRequest(
            host: "second",
            properties: [
                .init(name: "HostName", value: "second.example.com")
            ]
        )

        try SSHConfigWriter.apply(.add(request), in: configURL, propertyIndentation: .twoSpaces)

        let contents = try String(contentsOf: configURL, encoding: .utf8)
        XCTAssertEqual(
            contents,
            """
            Host first
              HostName first.example.com

            Host second
              HostName second.example.com

            """
        )
    }

    @MainActor
    func testEditingUserPreservesRepeatedSSHDirectivesInOrder() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let original = """
        Host work
            IdentityFile first
            User before
            identityfile second
            CertificateFile first-cert
            CertificateFile second-cert
            LocalForward 8000 localhost:80
            LocalForward 8443 localhost:443
            SendEnv LANG
            SendEnv LC_*

        """
        try original.write(to: configURL, atomically: true, encoding: .utf8)
        let entry = try XCTUnwrap(SSHConfigParser.loadEntries(from: directory.path).first)
        var properties = entry.editableProperties
        let userIndex = try XCTUnwrap(properties.firstIndex { $0.name == "User" })
        properties[userIndex].value = "after"
        let request = SSHConfigHostSaveRequest(host: entry.host, properties: properties)

        XCTAssertNil(SSHConfigWriter.validationError(for: request))
        try SSHConfigWriter.replaceHost(entry, with: request, in: configURL)
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), original.replacing("before", with: "after"))
    }

    @MainActor
    func testEditingMixedSeparatorsPreservesValuesAndMatchAndHostBoundaries() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let neighbors = """
        Match=all
            User=shared
        Host = neighbor
            IdentityFile=next

        """
        let original = """
        Host=work
            IdentityFile a
            IdentityFile b
            IdentityFile=c
            IdentityFile = d=e
            User= before
            SetEnv NAME=value=more

        """ + neighbors
        try original.write(to: configURL, atomically: true, encoding: .utf8)
        let entries = try SSHConfigParser.loadEntries(from: directory.path)
        XCTAssertEqual(entries.map(\.host), ["work", "neighbor"])
        let entry = try XCTUnwrap(entries.first)
        var properties = entry.editableProperties
        let userIndex = try XCTUnwrap(properties.firstIndex { $0.name == "User" })
        properties[userIndex].value = "after"
        let request = SSHConfigHostSaveRequest(host: entry.host, properties: properties)
        try SSHConfigWriter.replaceHost(entry, with: request, in: configURL)
        let expected = """
        Host work
            IdentityFile a
            IdentityFile b
            IdentityFile c
            IdentityFile d=e
            User after
            SetEnv NAME=value=more

        """ + neighbors
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), expected)
    }

    @MainActor
    func testEditingHostPreservesLeadingEqualsSignsAfterReload() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let original = """
        Host==work
            IdentityFile ordinary
            IdentityFile = =key
            IdentityFile===another
            User before

        """
        try original.write(to: configURL, atomically: true, encoding: .utf8)
        let entry = try XCTUnwrap(SSHConfigParser.loadEntries(from: directory.path).first)
        var properties = entry.editableProperties
        let userIndex = try XCTUnwrap(properties.firstIndex { $0.name == "User" })
        properties[userIndex].value = "after"
        let request = SSHConfigHostSaveRequest(host: entry.host, properties: properties)

        try SSHConfigWriter.replaceHost(entry, with: request, in: configURL)

        let reloaded = try XCTUnwrap(SSHConfigParser.loadEntries(from: directory.path).first)
        XCTAssertEqual(reloaded.host, "=work")
        XCTAssertEqual(reloaded.editableProperties.map(\.value), ["ordinary", "=key", "==another", "after"])
    }

    func testDuplicateSingleValueDirectiveBlocksSaveUntilExtraValueIsCleared() throws {
        var request = SSHConfigHostSaveRequest(host: "work", properties: [
            .init(name: "User", value: "first"),
            .init(name: "user", value: "second")
        ])
        XCTAssertEqual(SSHConfigWriter.validationError(for: request), .duplicateProperty("user"))
        XCTAssertThrowsError(try SSHConfigWriter.renderedEntry(for: request)) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .duplicateProperty("user"))
        }
        request.properties[1].value = ""
        XCTAssertEqual(try SSHConfigWriter.renderedEntry(for: request), "Host work\n    User first\n")
    }

    func testSSHConfigHostSaveRequestWritablePropertiesKeepsOrderAfterFilteringEmptyValues() {
        let request = SSHConfigHostSaveRequest(
            host: "production",
            properties: [
                .init(name: "User", value: "deploy"),
                .init(name: "Port", value: " "),
                .init(name: "HostName", value: "prod.example.com"),
                .init(name: "IdentityFile", value: "~/.ssh/id_prod")
            ]
        )

        XCTAssertEqual(
            request.writableProperties.map(\.name),
            ["User", "HostName", "IdentityFile"]
        )
    }

    func testSSHConfigWriterAppendsHostToEndWithBlankLineBeforeEntry() throws {
        let existingConfig = """
        Host first
            HostName first.example.com
        """
        let newEntry = """
        Host second
            HostName second.example.com

        """

        let config = SSHConfigWriter.append(entry: newEntry, to: existingConfig)

        XCTAssertEqual(
            config,
            """
            Host first
                HostName first.example.com

            Host second
                HostName second.example.com

            """
        )
    }

    func testSSHConfigWriterDoesNotAddExtraBlankLinesWhenFileAlreadyHasSeparator() throws {
        let existingConfig = """
        Host first
            HostName first.example.com


        """
        let newEntry = """
        Host second
            HostName second.example.com

        """

        let config = SSHConfigWriter.append(entry: newEntry, to: existingConfig)

        XCTAssertEqual(
            config,
            """
            Host first
                HostName first.example.com

            Host second
                HostName second.example.com

            """
        )
    }

    func testSSHConfigWriterCreatesMissingSSHDirectoryWithSecurePermissions() throws {
        let parentDirectory = try makeTemporaryDirectory()
        let sshDirectory = parentDirectory.appendingPathComponent("missing-ssh", isDirectory: true)
        let request = SSHConfigHostSaveRequest(
            host: "production",
            properties: [
                .init(name: "HostName", value: "example.com")
            ]
        )

        try SSHConfigWriter.appendHost(request, toDirectory: sshDirectory.path)

        var isDirectory: ObjCBool = false
        XCTAssertTrue(fileManager.fileExists(atPath: sshDirectory.path, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
        XCTAssertTrue(fileManager.fileExists(atPath: sshDirectory.appendingPathComponent("config").path))

        let permissions = try XCTUnwrap(
            fileManager.attributesOfItem(atPath: sshDirectory.path)[.posixPermissions] as? NSNumber
        )
        XCTAssertEqual(permissions.intValue & 0o777, 0o700)
    }

    func testSSHConfigWriterApplyAddUsesSnapshotAndRewritesWholeDocument() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let request = SSHConfigHostSaveRequest(
            host: "second",
            properties: [
                .init(name: "HostName", value: "second.example.com")
            ]
        )
        try """
        # Shared settings

        Host first
        \tHostName first.example.com
        """.write(to: configURL, atomically: true, encoding: .utf8)

        try SSHConfigWriter.apply(.add(request), in: configURL)

        let config = try String(contentsOf: configURL, encoding: .utf8)
        XCTAssertEqual(
            config,
            """
            # Shared settings

            Host first
                HostName first.example.com

            Host second
                HostName second.example.com

            """
        )
    }

    func testSSHConfigWriterDoesNotCreateBackupWhenBackupLimitIsZero() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let request = SSHConfigHostSaveRequest(
            host: "second",
            properties: [
                .init(name: "HostName", value: "second.example.com")
            ]
        )
        try """
        Host first
            HostName first.example.com

        """.write(to: configURL, atomically: true, encoding: .utf8)

        try SSHConfigWriter.apply(.add(request), in: configURL, backupLimit: 0)

        XCTAssertFalse(fileManager.fileExists(atPath: configBackupURL(for: configURL, index: 1).path))
    }

    func testSSHConfigWriterCreatesBackupBeforeOverwritingConfig() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let originalConfig = """
        Host first
            HostName first.example.com

        """
        let request = SSHConfigHostSaveRequest(
            host: "second",
            properties: [
                .init(name: "HostName", value: "second.example.com")
            ]
        )
        try originalConfig.write(to: configURL, atomically: true, encoding: .utf8)

        try SSHConfigWriter.apply(.add(request), in: configURL, backupLimit: 2)

        let backupContents = try String(contentsOf: configBackupURL(for: configURL, index: 1), encoding: .utf8)
        let updatedContents = try String(contentsOf: configURL, encoding: .utf8)
        XCTAssertEqual(backupContents, originalConfig)
        XCTAssertNotEqual(updatedContents, originalConfig)
        XCTAssertFalse(fileManager.fileExists(atPath: configBackupURL(for: configURL, index: 2).path))
    }

    func testSSHConfigWriterRotatesBackupsUpToSelectedLimit() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let firstRequest = SSHConfigHostSaveRequest(
            host: "first",
            properties: [
                .init(name: "HostName", value: "first.example.com")
            ]
        )
        let secondRequest = SSHConfigHostSaveRequest(
            host: "second",
            properties: [
                .init(name: "HostName", value: "second.example.com")
            ]
        )
        let thirdRequest = SSHConfigHostSaveRequest(
            host: "third",
            properties: [
                .init(name: "HostName", value: "third.example.com")
            ]
        )
        try "# base\n".write(to: configURL, atomically: true, encoding: .utf8)

        try SSHConfigWriter.apply(.add(firstRequest), in: configURL, backupLimit: 2)
        let afterFirstMutation = try String(contentsOf: configURL, encoding: .utf8)
        try SSHConfigWriter.apply(.add(secondRequest), in: configURL, backupLimit: 2)
        let afterSecondMutation = try String(contentsOf: configURL, encoding: .utf8)
        try SSHConfigWriter.apply(.add(thirdRequest), in: configURL, backupLimit: 2)

        XCTAssertEqual(
            try String(contentsOf: configBackupURL(for: configURL, index: 1), encoding: .utf8),
            afterSecondMutation
        )
        XCTAssertEqual(
            try String(contentsOf: configBackupURL(for: configURL, index: 2), encoding: .utf8),
            afterFirstMutation
        )
        XCTAssertFalse(fileManager.fileExists(atPath: configBackupURL(for: configURL, index: 3).path))
    }

    func testSSHConfigWriterReplacesSelectedHostBlock() throws {
        let existingConfig = """
        Host first
            HostName first.example.com

        Host second
            HostName second.example.com
            User old

        Host third
            HostName third.example.com

        """
        let entry = try configEntry(named: "second", in: existingConfig)
        let request = SSHConfigHostSaveRequest(
            host: "second-renamed",
            properties: [
                .init(name: "HostName", value: "new.example.com"),
                .init(name: "User", value: "deploy"),
                .init(name: "Port", value: "2222")
            ]
        )
        let renderedEntry = try SSHConfigWriter.renderedEntry(for: request)

        let config = try SSHConfigWriter.replace(
            entry: entry,
            with: renderedEntry,
            in: existingConfig,
            configPath: "/tmp/config"
        )

        XCTAssertEqual(
            config,
            """
            Host first
                HostName first.example.com

            Host second-renamed
                HostName new.example.com
                User deploy
                Port 2222

            Host third
                HostName third.example.com

            """
        )
    }

    func testSSHConfigWriterRejectsReplaceWhenFingerprintNoLongerMatchesCurrentFile() throws {
        let originalConfig = """
        Host production
            HostName old.example.com

        """
        let modifiedConfig = """
        Host production
            HostName changed.example.com

        """
        let entry = try configEntry(named: "production", in: originalConfig)
        let request = SSHConfigHostSaveRequest(
            host: "production",
            properties: [
                .init(name: "HostName", value: "new.example.com")
            ]
        )
        let renderedEntry = try SSHConfigWriter.renderedEntry(for: request)

        XCTAssertThrowsError(
            try SSHConfigWriter.replace(
                entry: entry,
                with: renderedEntry,
                in: modifiedConfig,
                configPath: "/tmp/config"
            )
        ) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
        }
    }

    func testSSHConfigWriterReplacePreservesCRLFLineEndings() throws {
        let existingConfig = [
            "Host first",
            "    HostName first.example.com",
            "",
            "Host second",
            "    HostName second.example.com",
            ""
        ].joined(separator: "\r\n")
        let entry = try configEntry(named: "second", in: existingConfig)
        let request = SSHConfigHostSaveRequest(
            host: "second",
            properties: [
                .init(name: "HostName", value: "updated.example.com"),
                .init(name: "User", value: "deploy")
            ]
        )
        let renderedEntry = try SSHConfigWriter.renderedEntry(for: request)

        let config = try SSHConfigWriter.replace(
            entry: entry,
            with: renderedEntry,
            in: existingConfig,
            configPath: "/tmp/config"
        )

        XCTAssertEqual(
            config,
            [
                "Host first",
                "    HostName first.example.com",
                "",
                "Host second",
                "    HostName updated.example.com",
                "    User deploy",
                ""
            ].joined(separator: "\r\n")
        )
    }

    func testSSHConfigWriterDeletesOnlySelectedHostBlockFromMiddle() throws {
        let existingConfig = """
        Host first
            HostName first.example.com

        Host second
            HostName second.example.com
            User deploy

        Host third
            HostName third.example.com

        """
        let entry = try configEntry(named: "second", in: existingConfig)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            """
            Host first
                HostName first.example.com

            Host third
                HostName third.example.com

            """
        )
    }

    func testSSHConfigWriterDeletesFirstHostBlockAndPreservesFollowingComment() throws {
        let existingConfig = """
        Host first
            HostName first.example.com
        # shared comment

        Host second
            HostName second.example.com

        """
        let entry = try configEntry(named: "first", in: existingConfig)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            """
            # shared comment

            Host second
                HostName second.example.com

            """
        )
    }

    func testSSHConfigWriterDeletesLastHostBlockAndPreservesLeadingCommentAndSpacing() throws {
        let existingConfig = """
        # global comment

        Host first
            HostName first.example.com

        Host second
            HostName second.example.com
            User deploy
        """
        let entry = try configEntry(named: "second", in: existingConfig)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            """
            # global comment

            Host first
                HostName first.example.com

            """
        )
    }

    func testSSHConfigWriterNormalizesPropertyIndentationAndPreservesCRLFCommentsAndTrailingSpacesOutsideDeletedBlock() throws {
        let existingConfig = [
            "Host first",
            "\tHostName first.example.com",
            "",
            "# keep this comment  ",
            "",
            "Host second",
            "\tHostName second.example.com",
            "\tUser deploy",
            "",
            "Host third",
            "    HostName third.example.com  ",
            "\tIdentityFile ~/.ssh/id_third"
        ].joined(separator: "\r\n") + "\r\n"
        let entry = try configEntry(named: "second", in: existingConfig)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            [
                "Host first",
                "    HostName first.example.com",
                "",
                "# keep this comment  ",
                "",
                "Host third",
                "    HostName third.example.com  ",
                "    IdentityFile ~/.ssh/id_third"
            ].joined(separator: "\r\n") + "\r\n"
        )
    }

    func testSSHConfigWriterCollapsesExtraBlankLinesAfterDeletingMiddleBlock() throws {
        let existingConfig = """
        Host first
            HostName first.example.com


        Host second
            HostName second.example.com


        Host third
            HostName third.example.com

        """
        let entry = try configEntry(named: "second", in: existingConfig)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            """
            Host first
                HostName first.example.com

            Host third
                HostName third.example.com

            """
        )
    }

    func testSSHConfigWriterDeletesOnlyEntryMatchedByFingerprintWhenHostNamesRepeat() throws {
        let existingConfig = """
        Host duplicate
            HostName first.example.com

        Host duplicate
            HostName second.example.com

        """
        let snapshot = SSHConfigParser.parseDocument(existingConfig, configPath: "/tmp/config")
        let entry = try XCTUnwrap(snapshot.entries.last)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            """
            Host duplicate
                HostName first.example.com

            """
        )
    }

    func testSSHConfigWriterUsesLineNumberToDeleteOneOfTwoIdenticalHostBlocks() throws {
        let existingConfig = """
        Host duplicate
            HostName same.example.com

        Host duplicate
            HostName same.example.com

        """
        let snapshot = SSHConfigParser.parseDocument(existingConfig, configPath: "/tmp/config")
        let entry = try XCTUnwrap(snapshot.entries.last)

        let config = try deleteConfigEntry(entry, from: existingConfig)

        XCTAssertEqual(
            config,
            """
            Host duplicate
                HostName same.example.com

            """
        )
    }

    func testDeletingMissingBlockDoesNotDeleteIdenticalBlockAtAnotherLine() throws {
        let block = "Host same\n    User deploy\n"
        let snapshot = SSHConfigParser.parseDocument(block + block, configPath: "/tmp/config")
        let target = try XCTUnwrap(snapshot.entries.last)
        XCTAssertThrowsError(try deleteConfigEntry(target, from: block)) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
        }
    }

    func testUpdatingOrDeletingFirstIdenticalBlockRejectsShiftedSiblingBeforeBackup() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let backupURL = configBackupURL(for: configURL, index: 1)
        let block = "Host same\n    User deploy\n"
        let snapshot = SSHConfigParser.parseDocument(block + block, configPath: configURL.path)
        let first = try XCTUnwrap(snapshot.entries.first)
        try block.write(to: configURL, atomically: true, encoding: .utf8)

        let request = SSHConfigHostSaveRequest(host: "renamed", properties: [])
        let mutations: [SSHConfigMutation] = [.update(entry: first, request: request), .delete(entry: first)]
        for mutation in mutations {
            XCTAssertThrowsError(try SSHConfigWriter.apply(mutation, in: configURL, backupLimit: 1)) { error in
                XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
            }
            XCTAssertFalse(fileManager.fileExists(atPath: backupURL.path))
            XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), block)
        }

        let current = try configEntry(named: "same", in: block, configPath: configURL.path)
        try SSHConfigWriter.apply(.delete(entry: current), in: configURL, backupLimit: 1)
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), "")
        XCTAssertEqual(try String(contentsOf: backupURL, encoding: .utf8), block)
    }

    func testIdenticalConfigInAnotherDirectoryDoesNotMatchSelectedHost() throws {
        let source = try makeTemporaryDirectory()
        let otherConfig = try makeTemporaryDirectory().appendingPathComponent("config")
        let block = "Host same\n    User deploy\n"
        try block.write(to: source.appendingPathComponent("config"), atomically: true, encoding: .utf8)
        try block.write(to: otherConfig, atomically: true, encoding: .utf8)
        let entry = try XCTUnwrap(SSHConfigParser.loadEntries(from: source.path).first)

        XCTAssertThrowsError(try SSHConfigWriter.deleteHost(entry, in: otherConfig)) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
        }
        XCTAssertEqual(try String(contentsOf: otherConfig, encoding: .utf8), block)
    }

    func testSSHConfigWriterRejectsDeleteWhenFingerprintNoLongerMatchesCurrentFile() throws {
        let originalConfig = """
        Host production
            HostName old.example.com

        """
        let modifiedConfig = """
        Host production
            HostName changed.example.com

        """
        let entry = try configEntry(named: "production", in: originalConfig)

        XCTAssertThrowsError(try deleteConfigEntry(entry, from: modifiedConfig)) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
        }
    }

    func testSSHConfigWriterRejectsLineBreaksInPropertyValues() throws {
        let request = SSHConfigHostSaveRequest(
            host: "production",
            properties: [
                .init(name: "ProxyCommand", value: "ssh jump\nmalformed")
            ]
        )

        XCTAssertThrowsError(try SSHConfigWriter.renderedEntry(for: request)) { error in
            XCTAssertEqual(error as? SSHConfigWriterError, .invalidPropertyValue("ProxyCommand"))
        }
    }

    func testUpdateCommentRejectsPrivateOnlyKeys() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        try writePrivateKey(to: privateURL)
        let key = try privateKey(named: "id_ed25519", in: directory)

        XCTAssertThrowsError(try SSHKeyStore().updateComment(for: key, comment: "new")) { error in
            guard case SSHKeyStoreError.commentRequiresPublicKey = error else {
                XCTFail("Expected commentRequiresPublicKey, got \(error)")
                return
            }
        }
    }

    func testChangePassphraseRunsSSHKeygenWithoutSecretsInArguments() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let argumentsURL = directory.appendingPathComponent("ssh-keygen-args.txt")
        let inputURL = directory.appendingPathComponent("ssh-keygen-input.txt")
        let sshKeygenURL = try writePassphraseChangingSSHKeygenScript(
            in: directory,
            argumentsURL: argumentsURL,
            inputURL: inputURL
        )
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        let key = try completePair(named: "id_ed25519", in: directory)

        try await SSHKeyStore(sshKeygenURL: sshKeygenURL).changePassphrase(
            for: key,
            oldPassphrase: "old secret",
            newPassphrase: "new secret"
        )

        let arguments = try String(contentsOf: argumentsURL, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        XCTAssertEqual(
            arguments,
            ["-p", "-f", privateURL.path]
        )

        let inputLines = try String(contentsOf: inputURL, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        XCTAssertEqual(inputLines, ["old secret", "new secret", "new secret"])
    }

    func testChangePassphraseRejectsPublicOnlyKeys() async throws {
        let directory = try makeTemporaryDirectory()
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePublicKey(to: publicURL)
        let key = try publicKey(named: "id_ed25519.pub", in: directory)

        do {
            try await SSHKeyStore().changePassphrase(
                for: key,
                oldPassphrase: "old",
                newPassphrase: "new"
            )
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.passphraseChangeRequiresPrivateKey = error else {
                XCTFail("Expected passphraseChangeRequiresPrivateKey, got \(error)")
                return
            }
        }
    }

    func testDeleteCompletePairRemovesPrivateAndPublicFiles() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        let key = try completePair(named: "id_ed25519", in: directory)

        try SSHKeyStore().delete(key)

        XCTAssertFalse(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: publicURL.path))
    }

    func testRenameCompletePairMovesBothFilesAndReturnsReferencePatchMap() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let configURL = directory.appendingPathComponent("config")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        try """
        Host production
            HostName example.com
            IdentityFile \(privateURL.path)
        Host unrelated
            IdentityFile \(privateURL.path)_work
        # comment path: \(privateURL.path)
        """.write(to: configURL, atomically: true, encoding: .utf8)
        let key = try completePair(named: "id_ed25519", in: directory)

        let renameResult = try SSHKeyStore().rename(key, to: "prod_ed25519")

        let renamedPrivateURL = directory.appendingPathComponent("prod_ed25519")
        let renamedPublicURL = directory.appendingPathComponent("prod_ed25519.pub")
        XCTAssertEqual(renameResult.keyID, renamedPrivateURL.path)
        XCTAssertEqual(
            renameResult.pathReplacements,
            [
                privateURL.path: renamedPrivateURL.path,
                publicURL.path: renamedPublicURL.path
            ]
        )
        XCTAssertFalse(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: renamedPrivateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: renamedPublicURL.path))
    }

    func testRenameRejectsInvalidNameAndLeavesFilesInPlace() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        let key = try completePair(named: "id_ed25519", in: directory)

        for invalidName in ["../prod", "prod\nkey"] {
            XCTAssertFalse(key.canUseReplacementName(invalidName))
            XCTAssertThrowsError(try SSHKeyStore().rename(key, to: invalidName)) { error in
                guard case SSHKeyStoreError.invalidKeyName = error else {
                    XCTFail("Expected invalidKeyName, got \(error)")
                    return
                }
            }
        }

        XCTAssertTrue(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("prod").path))
    }

    func testRenameRejectsExistingTargetAndLeavesOriginalFilesInPlace() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let existingURL = directory.appendingPathComponent("prod_ed25519")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        try writePrivateKey(to: existingURL)
        let key = try completePair(named: "id_ed25519", in: directory)

        XCTAssertThrowsError(try SSHKeyStore().rename(key, to: "prod_ed25519")) { error in
            guard case SSHKeyStoreError.keyNameAlreadyExists("prod_ed25519") = error else {
                XCTFail("Expected keyNameAlreadyExists, got \(error)")
                return
            }
        }

        XCTAssertTrue(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: existingURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("prod_ed25519.pub").path))
    }

    func testDuplicateCompletePairCopiesBothFilesWithoutMutatingSource() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL, comment: "original")
        let key = try completePair(named: "id_ed25519", in: directory)

        let newID = try SSHKeyStore().duplicate(key, to: "id_ed25519_copy")

        let copiedPrivateURL = directory.appendingPathComponent("id_ed25519_copy")
        let copiedPublicURL = directory.appendingPathComponent("id_ed25519_copy.pub")
        XCTAssertEqual(newID, copiedPrivateURL.path)
        XCTAssertEqual(
            try String(contentsOf: copiedPrivateURL, encoding: .utf8),
            try String(contentsOf: privateURL, encoding: .utf8)
        )
        XCTAssertEqual(
            try String(contentsOf: copiedPublicURL, encoding: .utf8),
            try String(contentsOf: publicURL, encoding: .utf8)
        )
        XCTAssertTrue(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: publicURL.path))
    }

    func testDuplicateRejectsExistingTargetAndDoesNotCreatePartialPair() throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let existingPublicURL = directory.appendingPathComponent("id_ed25519_copy.pub")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        try writePublicKey(to: existingPublicURL, comment: "existing")
        let key = try completePair(named: "id_ed25519", in: directory)

        XCTAssertThrowsError(try SSHKeyStore().duplicate(key, to: "id_ed25519_copy")) { error in
            guard case SSHKeyStoreError.keyNameAlreadyExists("id_ed25519_copy.pub") = error else {
                XCTFail("Expected keyNameAlreadyExists, got \(error)")
                return
            }
        }

        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("id_ed25519_copy").path))
        XCTAssertTrue(fileManager.fileExists(atPath: existingPublicURL.path))
    }

    func testRenamePublicOnlyKeyAppendsPubExtensionWhenNeeded() throws {
        let directory = try makeTemporaryDirectory()
        let publicURL = directory.appendingPathComponent("deploy.pub")
        try writePublicKey(to: publicURL)
        let key = try publicKey(named: "deploy.pub", in: directory)

        let renameResult = try SSHKeyStore().rename(key, to: "production")

        let renamedPublicURL = directory.appendingPathComponent("production.pub")
        XCTAssertEqual(renameResult.keyID, renamedPublicURL.path)
        XCTAssertEqual(renameResult.pathReplacements, [publicURL.path: renamedPublicURL.path])
        XCTAssertFalse(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: renamedPublicURL.path))
    }

    @MainActor
    func testGenerateKeyCreatesED25519PairWithComment() async throws {
        let directory = try makeTemporaryDirectory()
        let request = SSHKeyGenerationRequest(
            fileName: "id_ed25519",
            keyType: .ed25519,
            comment: "work laptop",
            passphrase: "fixture passphrase"
        )

        let generatedID = try await SSHKeyStore().generateKey(request, in: directory.path)

        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        XCTAssertEqual(generatedID, privateURL.path)
        XCTAssertTrue(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertTrue(try String(contentsOf: publicURL, encoding: .utf8).contains("work laptop"))

        let inventory = try SSHKeyStore().loadKeys(from: directory.path)
        let generatedKey = try XCTUnwrap(inventory.completePairs.first { $0.id == generatedID })
        XCTAssertEqual(generatedKey.kind, .completePair)
        XCTAssertEqual(generatedKey.type, "ED25519")
        XCTAssertEqual(generatedKey.comment, "work laptop")
    }

    func testGenerationRechecksAdvertisedTypesBeforeInvokingTheTool() async throws {
        let directory = try makeTemporaryDirectory()
        let arguments = directory.appending(path: "arguments")
        let tool = try writeGeneratingSSHKeygenScript(
            in: directory, argumentsURL: arguments, inputURL: directory.appending(path: "input")
        )
        let store = SSHKeyStore(sshKeygenURL: tool)
        let before = try fileManager.contentsOfDirectory(atPath: directory.path).sorted()
        let request = SSHKeyGenerationRequest(fileName: "hybrid", keyType: .mldsa87, comment: "", passphrase: nil)
        do {
            _ = try await store.generateKey(request, in: directory.path)
            XCTFail("An unadvertised algorithm must never reach generation")
        } catch SSHKeyStoreError.unavailableKeyType {}
        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.path).sorted(), before)

        let updated = try String(contentsOf: tool, encoding: .utf8)
            .replacingOccurrences(of: "[-t ecdsa |", with: "[-t mldsa87-p384 |")
        try updated.write(to: tool, atomically: false, encoding: .utf8)
        // The fixture only emits Ed25519, even when it advertises ML-DSA.
        do {
            _ = try await store.generateKey(request, in: directory.path)
            XCTFail("The generator ignored the requested type")
        } catch SSHKeyStoreError.invalidPublicKey {}
        let flags = try String(contentsOf: arguments, encoding: .utf8).components(separatedBy: .newlines)
        XCTAssertEqual(Array(flags.prefix(3)), ["-q", "-t", "mldsa87-p384"])
        XCTAssertFalse(flags.contains("-b"))
    }

    @MainActor
    func testGenerationRefreshesTypesAfterToolReplacementAtSamePath() async throws {
        let directory = try makeTemporaryDirectory()
        let tool = try writeValidSSHKeygenScript(named: "tool", in: directory, permissions: 0o755)
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setSSHKeygenPath(tool.path)
        let model = AppModel(dependencies: .live(keyStore: SSHKeyStore(sshKeygenURL: tool), preferences: preferences))
        await model.refreshSSHKeygenStatus().value
        XCTAssertTrue(model.sshKeygenStatus.keyTypes?.contains(.ed25519) == true)
        _ = try writeValidSSHKeygenScript(named: "tool", in: directory, permissions: 0o755, types: "rsa")
        do {
            try await model.generateKey(.init(fileName: "deploy", keyType: .ed25519, comment: "", passphrase: nil))
            XCTFail("Stale selection was accepted")
        } catch SSHKeyStoreError.unavailableKeyType {}
        try await waitUntil { @MainActor in !model.isCheckingSSHKeygen }
        XCTAssertEqual(model.sshKeygenStatus.keyTypes, [.rsa])
    }

    func testWrongGeneratedAlgorithmOrBlobNeverReachesDestination() async throws {
        let directory = try makeTemporaryDirectory()
        let tool = try writeGeneratingSSHKeygenScript(
            in: directory, argumentsURL: directory.appending(path: "args"), inputURL: directory.appending(path: "input")
        )
        let script = try String(contentsOf: tool, encoding: .utf8)
        let store = SSHKeyStore(sshKeygenURL: tool)
        let request = SSHKeyGenerationRequest(fileName: "deploy", keyType: .ed25519, comment: "", passphrase: nil)
        for mutation in [
            #"echo 'ssh-rsa AAAAB3NzaC1yc2E=' > "$output_path.pub""#,
            #"echo 'ssh-ed25519 AAAAB3NzaC1yc2E=' > "$output_path.pub""#,
            #"echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5' > "$output_path.pub""#,
            #": > "$output_path""#
        ] {
            let wrong = script.replacingOccurrences(of: "# fixture output", with: mutation)
            try wrong.write(to: tool, atomically: false, encoding: .utf8)
            do {
                _ = try await store.generateKey(request, in: directory.path)
                XCTFail("Unexpected key accepted")
            } catch SSHKeyStoreError.invalidPublicKey {}
            let names = try fileManager.contentsOfDirectory(atPath: directory.path)
            XCTAssertFalse(names.contains { $0.hasPrefix("deploy") || $0.hasPrefix(".keygen-") })
        }
    }

    @MainActor
    func testReadOnlyEnabledDuringGenerationPreventsPublication() async throws {
        try await checkReadOnlyDuringGeneration(duringProbe: false)
    }

    @MainActor
    func testReadOnlyEnabledDuringProbePreventsStagingAndLaunch() async throws {
        try await checkReadOnlyDuringGeneration(duringProbe: true)
    }

    @MainActor
    private func checkReadOnlyDuringGeneration(duringProbe: Bool) async throws {
        let directory = try makeTemporaryDirectory()
        let marker = directory.appending(path: "started")
        let release = directory.appending(path: "release")
        let tool = try writeGeneratingSSHKeygenScript(
            in: directory, argumentsURL: marker, inputURL: directory.appending(path: "input")
        )
        let probe = directory.appending(path: "probe")
        let hook = duringProbe ? #"if [ "$1" = "-?" ]; then"# : #"key_type="$3""#
        let script = try String(contentsOf: tool, encoding: .utf8).replacingOccurrences(
            of: hook, with: """
            \(hook)
            touch '\(probe.path)'
            attempt=0
            while [ "$attempt" -lt 100 ]; do
                attempt=$((attempt + 1))
                [ -f '\(release.path)' ] && break
                sleep 0.05
            done
            """
        )
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setSSHKeygenPath(tool.path)
        let model = AppModel(dependencies: .live(keyStore: SSHKeyStore(sshKeygenURL: tool), preferences: preferences))
        await model.refreshSSHKeygenStatus().value
        try script.write(to: tool, atomically: false, encoding: .utf8)
        let generation = Task {
            try await model.generateKey(.init(fileName: "deploy", keyType: .ed25519, comment: "", passphrase: nil))
        }
        try await waitUntil { @MainActor in FileManager.default.fileExists(atPath: probe.path) }
        if duringProbe {
            XCTAssertFalse(try fileManager.contentsOfDirectory(atPath: directory.path).contains { $0.hasPrefix(".keygen-") })
        }
        model.isReadOnlyModeEnabled = true
        try Data().write(to: release)
        do {
            try await generation.value
            XCTFail("Published after read-only was enabled")
        } catch ReadOnlyModeRestrictionError.unavailable {}
        XCTAssertEqual(fileManager.fileExists(atPath: marker.path), !duringProbe)
        let names = try fileManager.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(names.contains { $0.hasPrefix("deploy") || $0.hasPrefix(".keygen-") })
    }

    func testGenerateKeyPassphraseIsSentViaPseudoTerminalInsteadOfArguments() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let argumentsURL = directory.appendingPathComponent("ssh-keygen-generate-args.txt")
        let inputURL = directory.appendingPathComponent("ssh-keygen-generate-input.txt")
        let sshKeygenURL = try writeGeneratingSSHKeygenScript(
            in: directory,
            argumentsURL: argumentsURL,
            inputURL: inputURL
        )
        let request = SSHKeyGenerationRequest(
            fileName: "id_ed25519",
            keyType: .ed25519,
            comment: "secure comment",
            passphrase: "very secret"
        )

        let generatedID = try await SSHKeyStore(sshKeygenURL: sshKeygenURL).generateKey(request, in: directory.path)

        XCTAssertEqual(generatedID, privateURL.path)
        let arguments = try String(contentsOf: argumentsURL, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        let stagedPath = try XCTUnwrap(arguments.dropFirst(4).first)
        XCTAssertEqual(arguments, ["-q", "-t", "ed25519", "-f", stagedPath, "-C", "secure comment"])
        XCTAssertNotEqual(stagedPath, privateURL.path)
        let staging = URL(filePath: stagedPath).deletingLastPathComponent()
        XCTAssertEqual(staging.deletingLastPathComponent().path, directory.path)
        XCTAssertFalse(fileManager.fileExists(atPath: staging.path))

        let inputLines = try String(contentsOf: inputURL, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        XCTAssertEqual(inputLines, ["very secret", "very secret"])
    }

    func testGenerateKeyRejectsExistingTargetAndLeavesOriginalFilesInPlace() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        try writePrivateKey(to: privateURL)

        let request = SSHKeyGenerationRequest(
            fileName: "id_ed25519",
            keyType: .ed25519,
            comment: "new",
            passphrase: nil
        )

        do {
            _ = try await SSHKeyStore().generateKey(request, in: directory.path)
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.keyNameAlreadyExists("id_ed25519") = error else {
                XCTFail("Expected keyNameAlreadyExists, got \(error)")
                return
        }
        }

        XCTAssertEqual(
            try String(contentsOf: privateURL, encoding: .utf8),
            "-----BEGIN OPENSSH PRIVATE KEY-----\nprivate-key-data\n-----END OPENSSH PRIVATE KEY-----\n"
        )
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("id_ed25519.pub").path))
    }

    func testGenerateKeyRejectsInvalidName() async throws {
        let directory = try makeTemporaryDirectory()
        let request = SSHKeyGenerationRequest(
            fileName: "id_ed25519.pub",
            keyType: .ed25519,
            comment: "",
            passphrase: nil
        )

        do {
            _ = try await SSHKeyStore().generateKey(request, in: directory.path)
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.invalidKeyName = error else {
                XCTFail("Expected invalidKeyName, got \(error)")
                return
        }
        }
    }

    func testStoredKeygenErrorsRelocalizeNestedReasonsAndPreserveToolOutput() throws {
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localization = L10n(suiteName: suite)
        let path = "/tmp/ssh-keygen"
        let timeout = SSHKeyStoreError.keyGenerationFailed(.underlying(ProcessRunnerError.timedOut(path, 60)))
        let terminal = SSHKeyStoreError.passphraseChangeFailed(.underlying(ProcessRunnerError.pseudoTerminalUnavailable(EIO)))
        let file = SSHKeyStoreError.keyGenerationFailed(.expectedRegularFile)
        let output = "Expected a new regular key file."
        let external = SSHKeyStoreError.keyGenerationFailed(.output(output))

        for language in ["en", "ru"] {
            localization.language = language
            let timeoutDetail = localization.resolve("\(path) did not finish within \(60) seconds.")
            let terminalDetail = localization.resolve("Unable to allocate a pseudo-terminal: \(String(cString: strerror(EIO)))")
            let fileDetail = localization.resolve("Expected a new regular key file.")
            XCTAssertEqual(timeout.message(using: localization), localization.resolve("Unable to generate the SSH key: \(timeoutDetail)"))
            XCTAssertEqual(terminal.message(using: localization), localization.resolve("Unable to change the key passphrase: \(terminalDetail)"))
            XCTAssertEqual(file.message(using: localization), localization.resolve("Unable to generate the SSH key: \(fileDetail)"))
            XCTAssertEqual(external.message(using: localization), localization.resolve("Unable to generate the SSH key: \(output)"))
        }
    }

    func testGenerateKeyRemovesPartialFilesWhenSSHKeygenFails() async throws {
        let directory = try makeTemporaryDirectory()
        let failingSSHKeygenURL = try writeFailingSSHKeygenScript(in: directory)
        let request = SSHKeyGenerationRequest(
            fileName: "partial_key",
            keyType: .ed25519,
            comment: "partial",
            passphrase: nil
        )

        do {
            _ = try await SSHKeyStore(sshKeygenURL: failingSSHKeygenURL).generateKey(request, in: directory.path)
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.keyGenerationFailed(.output(let message)) = error else {
                XCTFail("Expected keyGenerationFailed, got \(error)")
                return
            }

            XCTAssertTrue(message.contains("simulated failure"))
        }

        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("partial_key").path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("partial_key.pub").path))
    }

    @MainActor
    func testReadOnlyBlocksGenerationAndWritableFailurePreservesConcurrentFile() async throws {
        let directory = try makeTemporaryDirectory()
        let tool = try writeFailingSSHKeygenScript(in: directory, createConcurrentFile: true)
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setReadOnlyModeEnabled(true)
        preferences.setSSHKeygenPath(tool.path)
        let model = AppModel(dependencies: .live(keyStore: SSHKeyStore(sshKeygenURL: tool), preferences: preferences))
        await model.refreshSSHKeygenStatus().value
        let request = SSHKeyGenerationRequest(fileName: "concurrent", keyType: .ed25519, comment: "", passphrase: nil)
        do {
            try await model.generateKey(request)
            XCTFail("Read-only mode must reject generation")
        } catch ReadOnlyModeRestrictionError.unavailable {}
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appending(path: "concurrent").path))
        model.isReadOnlyModeEnabled = false
        do {
            try await model.generateKey(request)
            XCTFail("Expected generation failure")
        } catch SSHKeyStoreError.keyGenerationFailed {}
        XCTAssertEqual(try String(contentsOf: directory.appending(path: "concurrent"), encoding: .utf8), "independent")
        XCTAssertFalse(try fileManager.contentsOfDirectory(atPath: directory.path).contains { $0.hasPrefix(".keygen-") })
    }

    func testGenerationDoesNotReplaceDanglingDestinationsOrLeaveHalfAPair() async throws {
        for name in ["deploy", "deploy.pub"] {
            let directory = try makeTemporaryDirectory()
            let link = directory.appending(path: name)
            try fileManager.createSymbolicLink(atPath: link.path, withDestinationPath: "offline")
            let request = SSHKeyGenerationRequest(fileName: "deploy", keyType: .ed25519, comment: "", passphrase: nil)
            do {
                _ = try await SSHKeyStore().generateKey(request, in: directory.path)
                XCTFail("Expected a collision")
            } catch SSHKeyStoreError.keyNameAlreadyExists(let target) {
                XCTAssertEqual(target, name)
            }
            XCTAssertEqual(try fileManager.destinationOfSymbolicLink(atPath: link.path), "offline")
            XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.path), [name])
        }
    }

    func testGenerateKeyFailsClearlyWhenSSHKeygenIsMissing() async throws {
        let directory = try makeTemporaryDirectory()
        let missingSSHKeygenURL = directory.appendingPathComponent("missing-ssh-keygen")
        let request = SSHKeyGenerationRequest(
            fileName: "id_missing_tool",
            keyType: .ed25519,
            comment: "missing",
            passphrase: nil
        )

        do {
            _ = try await SSHKeyStore(sshKeygenURL: missingSSHKeygenURL).generateKey(request, in: directory.path)
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.sshKeygenUnavailable(.missing(let path)) = error else {
                XCTFail("Expected sshKeygenUnavailable missing, got \(error)")
                return
            }

            XCTAssertEqual(path, normalizedExternalToolPath(missingSSHKeygenURL.path))
            let displayPath = ExternalToolPath.displayPath(for: path)
            XCTAssertEqual(
                error.localizedDescription,
                L10n.text("ssh-keygen was not found at \(displayPath). Choose the binary in Settings to enable key generation and passphrase changes.")
            )
        }

        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("id_missing_tool").path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("id_missing_tool.pub").path))
    }

    func testGenerateKeyFailsClearlyWhenSSHKeygenIsNotExecutable() async throws {
        let directory = try makeTemporaryDirectory()
        let nonExecutableSSHKeygenURL = try writeNoopScript(named: "ssh-keygen", in: directory, permissions: 0o644)
        let request = SSHKeyGenerationRequest(
            fileName: "id_non_executable_tool",
            keyType: .ed25519,
            comment: "not executable",
            passphrase: nil
        )

        do {
            _ = try await SSHKeyStore(sshKeygenURL: nonExecutableSSHKeygenURL).generateKey(request, in: directory.path)
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.sshKeygenUnavailable(.notExecutable(let path)) = error else {
                XCTFail("Expected sshKeygenUnavailable notExecutable, got \(error)")
                return
            }

            XCTAssertEqual(path, normalizedExternalToolPath(nonExecutableSSHKeygenURL.path))
            let displayPath = ExternalToolPath.displayPath(for: path)
            XCTAssertEqual(
                error.localizedDescription,
                L10n.text("ssh-keygen at \(displayPath) is not executable. Choose a valid binary in Settings.")
            )
        }

        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("id_non_executable_tool").path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("id_non_executable_tool.pub").path))
    }

    func testChangePassphraseFailsClearlyWhenSSHKeygenIsMissing() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let missingSSHKeygenURL = directory.appendingPathComponent("missing-ssh-keygen")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        let key = try completePair(named: "id_ed25519", in: directory)

        do {
            try await SSHKeyStore(sshKeygenURL: missingSSHKeygenURL).changePassphrase(
                for: key,
                oldPassphrase: "old",
                newPassphrase: "new"
            )
            XCTFail("Expected an error, but none was thrown")
        } catch {
            guard case SSHKeyStoreError.sshKeygenUnavailable(.missing(let path)) = error else {
                XCTFail("Expected sshKeygenUnavailable missing, got \(error)")
                return
            }

            XCTAssertEqual(path, normalizedExternalToolPath(missingSSHKeygenURL.path))
            let displayPath = ExternalToolPath.displayPath(for: path)
            XCTAssertEqual(
                error.localizedDescription,
                L10n.text("ssh-keygen was not found at \(displayPath). Choose the binary in Settings to enable key generation and passphrase changes.")
            )
        }
    }

    func testAvailableKeyNameSuggestsFirstFreeSuffix() throws {
        let directory = try makeTemporaryDirectory()
        try writePrivateKey(to: directory.appendingPathComponent("id_ed25519"))

        let availableName = try SSHKeyStore().availableKeyName(for: "id_ed25519", in: directory.path)

        XCTAssertEqual(availableName, "id_ed25519_1")
    }

    func testAvailableKeyNameSkipsOccupiedSuffixes() throws {
        let directory = try makeTemporaryDirectory()
        try writePrivateKey(to: directory.appendingPathComponent("id_ed25519"))
        try writePrivateKey(to: directory.appendingPathComponent("id_ed25519_1"))

        let availableName = try SSHKeyStore().availableKeyName(for: "id_ed25519", in: directory.path)

        XCTAssertEqual(availableName, "id_ed25519_2")
    }

    @MainActor
    func testDeleteAfterReloadRejectsChangedOrMissingHostWithoutHidingOtherEntries() async throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        let model = AppModel(dependencies: AppModelDependencies(
            keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
            configStorage: SSHConfigStorage(),
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))
        let other = "Host other\n    User guest\n"
        try ("Host work\n    User old\n" + other).write(to: configURL, atomically: true, encoding: .utf8)
        try await model.reloadConfigEntries(from: model.sshDirectoryPath)
        let confirmed = try XCTUnwrap(model.configEntries.first { $0.host == "work" })

        for contents in ["Host work\n    User old\n" + other + "# changed\n", "Host work\n    User new\n" + other, other] {
            try contents.write(to: configURL, atomically: true, encoding: .utf8)
            try await model.reloadConfigEntries(from: model.sshDirectoryPath)
            model.selectedConfigEntryID = model.configEntries.first { $0.host == "other" }?.id
            do {
                try await model.deleteConfigHost(confirmed)
                XCTFail("Expected stale confirmation to be rejected")
            } catch {
                XCTAssertEqual(error as? SSHConfigWriterError, .hostBlockNotFound)
            }
            XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), contents)
            XCTAssertEqual(model.selectedConfigEntry?.host, "other")
            XCTAssertNil(model.notification)
            XCTAssertNil(model.configErrorMessage)
        }
    }

    @MainActor
    func testCommittedAddAndUpdateDoNotInviteRetryAfterReloadFailure() async throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appending(path: "config")
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        for adding in [true, false] {
            try Data("Host original\n".utf8).write(to: config)
            let entry = try XCTUnwrap(SSHConfigParser.loadEntries(from: directory.path).first)
            let model = AppModel(configEntries: [entry], dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: FakeSSHConfigStorage(loadEntriesResult: nil, saveDirectory: directory),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            ))
            model.loadedConfigDirectoryPath = model.sshDirectoryPath
            model.configHostStatuses[entry.id] = .reachable

            let request = SSHConfigHostSaveRequest(host: "work", properties: [])
            if adding {
                try await model.addConfigHost(request)
            } else {
                try await model.updateConfigHost(entry, with: request)
            }

            let hosts = try SSHConfigParser.loadEntries(from: directory.path).map(\.host)
            XCTAssertEqual(hosts, adding ? ["original", "work"] : ["work"])
            XCTAssertTrue(model.configEntries.isEmpty)
            XCTAssertTrue(model.originalConfigEntries.isEmpty)
            XCTAssertTrue(model.configHostStatuses.isEmpty)
            XCTAssertNil(model.selectedConfigEntryID)
            XCTAssertNil(model.loadedConfigDirectoryPath)
            XCTAssertEqual(model.notification?.kind, .warning)
            let operation = adding
                ? L10n.text("Added SSH config host \(request.host)")
                : L10n.text("Updated SSH config host \(request.host)")
            assertConfigReloadWarning(model.configErrorMessage, after: operation)
        }
    }

    @MainActor
    func testCommittedDeleteReturnsNormallyAndClearsStaleListWhenReloadFails() async throws {
        let directory = try makeTemporaryDirectory()
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        let entry = makeConfigEntry(host: "work", lineNumber: 1, fingerprint: "work")
        let storage = FakeSSHConfigStorage(loadEntriesResult: nil)
        let model = AppModel(
            configEntries: [entry],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: storage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )
        model.loadedConfigDirectoryPath = model.sshDirectoryPath
        model.configHostStatuses[entry.id] = .checking

        try await model.deleteConfigHost(entry)

        let deletedHosts = await storage.deletedHosts
        XCTAssertEqual(deletedHosts, ["work"])
        XCTAssertTrue(model.configEntries.isEmpty)
        XCTAssertTrue(model.originalConfigEntries.isEmpty)
        XCTAssertTrue(model.configHostStatuses.isEmpty)
        XCTAssertNil(model.selectedConfigEntryID)
        XCTAssertNil(model.loadedConfigDirectoryPath)
        let message = try XCTUnwrap(model.configErrorMessage)
        let operation = L10n.text("Deleted SSH config host \(entry.host)")
        assertConfigReloadWarning(message, after: operation)
        XCTAssertEqual(model.notification?.message, message)

        let warning = try XCTUnwrap(model.notification)
        let localization = L10n(suiteName: suite)
        for language in ["en", "ru"] {
            localization.language = language
            let deleted = localization.resolve("Deleted SSH config host \(entry.host)")
            let expected = localization.resolve("\(deleted), but the list couldn’t reload. Choose Refresh Config to try again.")
            XCTAssertEqual(warning.message(using: localization), expected)
        }
    }

    @MainActor
    func testVisibleNotificationChangesLanguageWithoutReplacingTimedBanner() throws {
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(try makeTemporaryDirectory().path)
        let model = AppModel(dependencies: AppModelDependencies(
            keyStorage: RecordingSSHKeyStorage(),
            configStorage: RecordingSSHConfigStorage(),
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))
        let localization = L10n(suiteName: suite)
        localization.language = "en"
        model.showNotification("Read-only mode is off", kind: .success, fixedDuration: .seconds(1.5))
        let banner = try XCTUnwrap(model.notification)
        XCTAssertEqual(banner.message(using: localization), "Read-only mode is off")

        localization.language = "ru"
        XCTAssertEqual(banner.message(using: localization), localization.resolve("Read-only mode is off"))
        XCTAssertEqual(model.notification?.id, banner.id)
        XCTAssertEqual(banner.fixedDuration, .seconds(1.5))
    }

    @MainActor
    func testDeleteSelectedConfigEntryReloadsEntriesSelectsNextEntryAndShowsNotification() async throws {
        let initialEntries = [
            makeConfigEntry(host: "first", lineNumber: 1, fingerprint: "first"),
            makeConfigEntry(host: "second", lineNumber: 4, fingerprint: "second"),
            makeConfigEntry(host: "third", lineNumber: 7, fingerprint: "third")
        ]
        let updatedEntries = [
            makeConfigEntry(host: "first", lineNumber: 1, fingerprint: "first"),
            makeConfigEntry(host: "third", lineNumber: 4, fingerprint: "third")
        ]
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let configStorage = FakeSSHConfigStorage(loadEntriesResult: updatedEntries)
        let model = AppModel(
            configEntries: initialEntries,
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: configStorage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )
        let expectedSelectedID = initialEntries[1].id
        model.selectedConfigEntryID = expectedSelectedID

        try await model.deleteConfigHost(initialEntries[1])

        let deletedHosts = await configStorage.deletedHosts
        let configHosts = model.configEntries.map { $0.host }
        let selectedConfigEntryID = model.selectedConfigEntryID
        let updatedSelectedID = updatedEntries[1].id
        let notificationMessage = model.notification?.message
        let configErrorMessage = model.configErrorMessage
        XCTAssertEqual(deletedHosts, ["second"])
        XCTAssertEqual(configHosts, ["first", "third"])
        XCTAssertEqual(selectedConfigEntryID, updatedSelectedID)
        XCTAssertEqual(notificationMessage, L10n.text("Deleted SSH config host \(initialEntries[1].host)"))
        XCTAssertNil(configErrorMessage)
    }

    @MainActor
    func testDeleteSelectedConfigEntryClearsSelectionWhenLastEntryRemoved() async throws {
        let initialEntry = makeConfigEntry(host: "solo", lineNumber: 1, fingerprint: "solo")
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let configStorage = FakeSSHConfigStorage(loadEntriesResult: [])
        let model = AppModel(
            configEntries: [initialEntry],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: configStorage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )
        let initialEntryID = initialEntry.id
        model.selectedConfigEntryID = initialEntryID

        try await model.deleteConfigHost(initialEntry)

        let configEntries = model.configEntries
        let selectedConfigEntryID = model.selectedConfigEntryID
        let notificationMessage = model.notification?.message
        XCTAssertTrue(configEntries.isEmpty)
        XCTAssertNil(selectedConfigEntryID)
        XCTAssertEqual(notificationMessage, L10n.text("Deleted SSH config host \(initialEntry.host)"))
    }

    func testIdentityFileOptionsIncludeAllPrivateKeysDeduplicateAndUseTildePaths() {
        let sharedPath = "/Users/tester/.ssh/id_shared"
        let options = SSHConfigIdentityFileCatalog.options(
            keys: [
                makeKeyItem(name: "id_work", privateKeyPath: "/Users/tester/.ssh/id_work"),
                makeKeyItem(name: "shared_pair", privateKeyPath: sharedPath)
            ],
            otherKeys: [
                makeKeyItem(name: "legacy_rsa", kind: .privateKey, publicKeyPath: nil, privateKeyPath: "/opt/keys/legacy_rsa"),
                makeKeyItem(name: "shared_standalone", kind: .privateKey, publicKeyPath: nil, privateKeyPath: sharedPath),
                makeKeyItem(name: "public_only", kind: .publicKey, publicKeyPath: "/Users/tester/.ssh/public_only.pub", privateKeyPath: nil)
            ],
            homeDirectoryPath: "/Users/tester"
        )

        XCTAssertEqual(
            options,
            [
                SSHConfigIdentityFileOption(keyName: "id_work", value: "~/.ssh/id_work"),
                SSHConfigIdentityFileOption(keyName: "legacy_rsa", value: "/opt/keys/legacy_rsa"),
                SSHConfigIdentityFileOption(keyName: "shared_pair", value: "~/.ssh/id_shared")
            ]
        )
    }

    func testIdentityFilePickerQuotesSubfoldersAndPreservesManualArguments() throws {
        let option = try XCTUnwrap(SSHConfigIdentityFileCatalog.options(
            keys: [makeKeyItem(name: "team", privateKeyPath: "/Users/tester/.ssh/Team Keys/team")],
            otherKeys: [], homeDirectoryPath: "/Users/tester"
        ).first)
        let entry = try SSHConfigWriter.renderedEntry(for: .init(host: "work", properties: [
            .init(name: "IdentityFile", value: option.configValue),
            .init(name: "IdentityFile", value: #""~/Other Keys/key" # fallback"#)
        ]))
        XCTAssertEqual(entry, """
        Host work
            IdentityFile "~/.ssh/Team Keys/team"
            IdentityFile "~/Other Keys/key" # fallback

        """)
    }

    func testIdentityFileRenameQuotesNewPathAndCanRenameItAgain() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appendingPathComponent("config")
        try Data("Host dev\n    IdentityFile=~/old # keep\n".utf8).write(to: config)
        let old = directory.appendingPathComponent("old").path
        let new = directory.appendingPathComponent("prod \"key\"").path
        var document = try SSHConfigDocument.load(fromDirectory: directory.path)
        XCTAssertTrue(document.renameIdentityFileReferences([old: new], homeDirectoryPath: directory.path))
        try document.write(propertyIndentation: .default, backupLimit: 0)
        XCTAssertEqual(try String(contentsOf: config, encoding: .utf8),
                       "Host dev\n    IdentityFile=\"~/prod \\\"key\\\"\" # keep\n")
        document = try SSHConfigDocument.load(fromDirectory: directory.path)
        XCTAssertTrue(document.renameIdentityFileReferences([new: old], homeDirectoryPath: directory.path))
        try document.write(propertyIndentation: .default, backupLimit: 0)
        XCTAssertEqual(try String(contentsOf: config, encoding: .utf8), "Host dev\n    IdentityFile=\"~/old\" # keep\n")
    }

    func testIdentityFileMenuAndRenameAgreeWhenHomeIsASymlink() throws {
        let directory = try makeTemporaryDirectory()
        let home = directory.appending(path: "home")
        let alias = directory.appending(path: "alias")
        try fileManager.createDirectory(at: home, withIntermediateDirectories: false)
        try fileManager.createSymbolicLink(at: alias, withDestinationURL: home)
        let config = directory.appending(path: "config")
        try Data("Host dev\n    IdentityFile ~/old\n".utf8).write(to: config)
        let old = home.appending(path: "old").path
        let new = home.appending(path: "new").path
        let options = SSHConfigIdentityFileCatalog.options(
            keys: [makeKeyItem(name: "new", privateKeyPath: new)], otherKeys: [], homeDirectoryPath: alias.path
        )
        XCTAssertEqual(options.map(\.value), ["~/new"])

        var document = try SSHConfigDocument.load(from: config)
        XCTAssertTrue(document.renameIdentityFileReferences([old: new], homeDirectoryPath: alias.path))
        try document.write(propertyIndentation: .default, backupLimit: 0)
        XCTAssertEqual(try String(contentsOf: config, encoding: .utf8), "Host dev\n    IdentityFile ~/new\n")
    }

    func testIdentityFilePickerSupportMatchesOnlyIdentityFileProperties() {
        XCTAssertTrue(SSHConfigHostPropertyDefinition.isIdentityFilePropertyName("IdentityFile"))
        XCTAssertTrue(SSHConfigHostPropertyDefinition.isIdentityFilePropertyName(" identityfile "))
        XCTAssertFalse(SSHConfigHostPropertyDefinition.isIdentityFilePropertyName("CertificateFile"))
    }

    @MainActor
    func testConfigDetailCopiesFullValuesForAnyDirective() throws {
        let directory = try makeTemporaryDirectory()
        let certificate = "/Users/Test User/" + String(repeating: "long folder/", count: 16) + "work-cert.pub"
        let custom = "first  second " + String(repeating: "third ", count: 32) + "last"
        let expected = ["Port": "2222", "CertificateFile": certificate, "CustomDirective": custom]
        let config = """
        Host example
            Port 2222
            CertificateFile \(certificate)
            CustomDirective \(custom)
        """
        try config.write(to: directory.appendingPathComponent("config"), atomically: true, encoding: .utf8)
        let entry = try XCTUnwrap(SSHConfigParser.loadEntries(from: directory.path).first)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let model = try makeCopyModel(in: directory, pasteboard: pasteboard)
        let detail = SSHConfigDetailView(
            entry: entry,
            emptyState: AppEmptyStateContent(title: "", message: "", systemImage: "doc"),
            onCopy: model.copyDetailValue
        )

        for (name, value) in expected {
            let field = try XCTUnwrap(entry.fields.first { $0.name == name })
            let previousID = model.notification?.id
            detail.detailField(for: field).copyValue()
            XCTAssertEqual(pasteboard.string(forType: .string), value, name)
            let notification = try XCTUnwrap(model.notification)
            XCTAssertNotEqual(notification.id, previousID)
            XCTAssertEqual(notification.kind, .success)
            XCTAssertEqual(notification.message, L10n.text("Copied to clipboard"))
        }
    }

    @MainActor
    func testIdentityFilePickerPreservesOrderAndDisambiguatesNormalizedNames() {
        let options = [
            SSHConfigIdentityFileOption(keyName: "id_prod", value: "~/.ssh/id_prod"),
            SSHConfigIdentityFileOption(keyName: "id_unique", value: "~/.ssh/id_unique"),
            SSHConfigIdentityFileOption(keyName: "ID_PROD", value: "/opt/keys/ID_PROD")
        ]
        let items = SSHConfigIdentityFileMenuPresentation.items(for: options)
        XCTAssertEqual(items.map(\.value), options)
        XCTAssertEqual(items.map(\.title), [
            "id_prod • ~/.ssh/id_prod", "id_unique", "ID_PROD • /opt/keys/ID_PROD"
        ])
        XCTAssertTrue(SSHConfigIdentityFileMenuPresentation.items(for: []).isEmpty)
    }

    @MainActor
    func testRenameSelectedKeyPropagatesFailureAndKeepsErrorMessage() async throws {
        let key = makeKeyItem(name: "id_ed25519")
        let keyStorage = FakeSSHKeyStorage(renameError: SSHKeyStoreError.invalidKeyName)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )
        let selectedKeyID = key.id
        let keyName = key.name
        model.selectedKeyID = selectedKeyID

        do {
            try await model.renameSelectedKey(to: "../prod")
            XCTFail("Expected renameSelectedKey to throw")
        } catch {
            guard case SSHKeyStoreError.invalidKeyName = error else {
                XCTFail("Expected invalidKeyName, got \(error)")
                return
            }
        }

        let keyErrorMessage = model.keyErrorMessage
        let reason = L10n.text("Use a file name without path separators.")
        XCTAssertEqual(keyErrorMessage, L10n.text("Unable to rename \(keyName): \(reason)"))
    }

    @MainActor
    func testRenameSelectedKeyUpdatesConfigIdentityFileReferencesViaDocumentStorage() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let configURL = directory.appendingPathComponent("config")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        try """
        Host production
            IdentityFile \(privateURL.path)
        Host staging
            User deploy
        """.write(to: configURL, atomically: true, encoding: .utf8)

        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(directory.path)

        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: SSHConfigStorage(),
                hostReachabilityChecker: RecordingSSHHostReachabilityChecker(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.loadKeysIfNeeded()
        model.selectedKeyID = privateURL.path
        await model.loadConfigIfNeeded()
        let staging = try XCTUnwrap(model.configEntries.first { $0.host == "staging" })
        model.selectedConfigEntryID = staging.id
        model.configHostStatuses[staging.id] = .reachable

        try await model.renameSelectedKey(to: "prod_ed25519")

        let renamedPrivateURL = directory.appendingPathComponent("prod_ed25519")
        let config = try String(contentsOf: configURL, encoding: .utf8)
        XCTAssertTrue(config.contains("IdentityFile \(renamedPrivateURL.path)"))
        XCTAssertFalse(config.contains("IdentityFile \(privateURL.path)\n"))
        let production = try XCTUnwrap(model.configEntries.first { $0.host == "production" })
        XCTAssertEqual(production.editableProperties.first?.value, renamedPrivateURL.path)
        let current = try XCTUnwrap(model.selectedConfigEntry)
        XCTAssertEqual(current.id, staging.id)
        XCTAssertTrue(model.configHostStatuses.isEmpty)
        XCTAssertNotEqual(current.documentFingerprint, staging.documentFingerprint)
        try await model.updateConfigHost(current, with: .init(
            host: current.host, properties: [.init(name: "User", value: "ops")]
        ))
        XCTAssertEqual(model.selectedConfigEntry?.user, "ops")
    }

    @MainActor
    func testRenameRefreshesOnlyLoadedConfigAndKeepsCommittedRenameWhenReloadFails() async throws {
        let directory = try makeTemporaryDirectory()
        try writeCompletePair(named: "first", in: directory)
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        let model = AppModel(dependencies: AppModelDependencies(
            keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
            configStorage: FakeSSHConfigStorage(loadEntriesResult: nil),
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))
        await model.loadKeysIfNeeded()
        try await model.renameSelectedKey(to: "second")
        XCTAssertEqual(model.selectedKey?.name, "second")
        XCTAssertNil(model.configErrorMessage)

        let host = makeConfigEntry(host: "work", lineNumber: 1, fingerprint: "work")
        model.loadedConfigDirectoryPath = model.sshDirectoryPath
        model.configEntries = [host]
        model.originalConfigEntries = [host]
        model.selectedConfigEntryID = host.id
        try await model.renameSelectedKey(to: "third")
        XCTAssertEqual(model.selectedKey?.name, "third")
        XCTAssertTrue(model.configEntries.isEmpty)
        XCTAssertTrue(model.originalConfigEntries.isEmpty)
        XCTAssertNil(model.selectedConfigEntryID)
        XCTAssertNil(model.loadedConfigDirectoryPath)
        assertConfigReloadWarning(model.configErrorMessage, after: L10n.text("Renamed SSH key"))
        XCTAssertEqual(model.notification?.kind, .warning)
    }

    @MainActor
    func testRenameSelectedKeyRollsBackFilesWhenConfigReferenceRewriteFails() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL)
        let key = try completePair(named: "id_ed25519", in: directory)

        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(directory.path)

        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: FailingRenameIdentitySSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )
        model.selectedKeyID = key.id

        do {
            try await model.renameSelectedKey(to: "prod_ed25519")
            XCTFail("Expected renameSelectedKey to throw")
        } catch let error as TestError {
            XCTAssertEqual(error, .expectedFailure)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertTrue(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("prod_ed25519").path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("prod_ed25519.pub").path))
    }

    @MainActor
    func testDuplicateSelectedKeyPropagatesFailureAndKeepsErrorMessage() async {
        let key = makeKeyItem(name: "id_ed25519")
        let duplicateName = "id_ed25519_copy"
        let keyStorage = FakeSSHKeyStorage(duplicateError: SSHKeyStoreError.keyNameAlreadyExists(duplicateName))
        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )
        let selectedKeyID = key.id
        let keyName = key.name
        model.selectedKeyID = selectedKeyID

        do {
            try await model.duplicateSelectedKey(to: duplicateName)
            XCTFail("Expected duplicateSelectedKey to throw")
        } catch {
            guard case SSHKeyStoreError.keyNameAlreadyExists("id_ed25519_copy") = error else {
                XCTFail("Expected keyNameAlreadyExists, got \(error)")
                return
            }
        }

        let keyErrorMessage = model.keyErrorMessage
        let reason = L10n.text("A key file named \(duplicateName) already exists.")
        XCTAssertEqual(
            keyErrorMessage,
            L10n.text("Unable to duplicate \(keyName): \(reason)")
        )
    }

    func testAppPreferencesUsesDefaultSSHDirectoryWhenValueIsMissing() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        XCTAssertEqual(preferences.sshDirectoryPath, SSHWorkspacePath.defaultDirectoryPath)
    }

    func testAppPreferencesPersistsNormalizedSSHDirectory() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        let expectedPath = SSHWorkspacePath.normalizeDirectoryPath("~/custom-ssh/")

        preferences.setSSHDirectoryPath("~/custom-ssh/")

        XCTAssertEqual(preferences.sshDirectoryPath, expectedPath)
    }

    func testAppPreferencesUsesDefaultSSHKeygenPathWhenValueIsMissing() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        XCTAssertEqual(preferences.sshKeygenPath, ExternalTool.sshKeygen.defaultPath)
    }

    func testAppPreferencesPersistsNormalizedSSHKeygenPath() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        let expectedPath = ExternalToolPath.normalizeExecutablePath(
            "~/custom-bin/ssh-keygen",
            defaultPath: ExternalTool.sshKeygen.defaultPath
        )

        preferences.setSSHKeygenPath("  ~/custom-bin/ssh-keygen  ")

        XCTAssertEqual(preferences.sshKeygenPath, expectedPath)
    }

    func testAppPreferencesResetsEmptySSHKeygenPathToDefault() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        preferences.setSSHKeygenPath("")

        XCTAssertEqual(preferences.sshKeygenPath, ExternalTool.sshKeygen.defaultPath)
    }

    func testAppPreferencesUsesDefaultHostPropertyIndentationWhenValueIsMissing() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        XCTAssertEqual(preferences.hostPropertyIndentation, .fourSpaces)
    }

    func testAppPreferencesPersistsHostPropertyIndentation() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        preferences.setHostPropertyIndentation(.twoSpaces)

        XCTAssertEqual(preferences.hostPropertyIndentation, .twoSpaces)
    }

    func testAppPreferencesUsesZeroConfigBackupLimitByDefault() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        XCTAssertEqual(preferences.configBackupLimit, 0)
    }

    func testAppPreferencesPersistsClampedConfigBackupLimit() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        preferences.setConfigBackupLimit(8)

        XCTAssertEqual(preferences.configBackupLimit, 5)
    }

    func testAppPreferencesPersistsReadOnlyMode() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        XCTAssertFalse(preferences.isReadOnlyModeEnabled)

        preferences.setReadOnlyModeEnabled(true)

        XCTAssertTrue(preferences.isReadOnlyModeEnabled)
    }

    func testAppPreferencesUsesSystemAppearanceForMissingOrUnknownValue() throws {
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(AppPreferences(userDefaults: defaults).appAppearance, .system)

        defaults.set("unknown", forKey: "appAppearance")
        XCTAssertEqual(AppPreferences(userDefaults: defaults).appAppearance, .system)
    }

    func testAppPreferencesDefaultsToDockAndMenuBarPresence() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)

        XCTAssertEqual(preferences.appPresenceMode, .dockAndMenuBar)
    }

    @MainActor
    func testAppModelPersistsHostPropertyIndentationChange() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        model.hostPropertyIndentation = .twoSpaces

        XCTAssertEqual(preferences.hostPropertyIndentation, .twoSpaces)
    }

    @MainActor
    func testAppModelPersistsConfigBackupLimitChange() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        model.configBackupLimit = 3

        XCTAssertEqual(preferences.configBackupLimit, 3)
    }

    @MainActor
    func testAppModelPersistsReadOnlyModeChange() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        model.isReadOnlyModeEnabled = true

        XCTAssertTrue(preferences.isReadOnlyModeEnabled)
    }

    @MainActor
    func testAppModelPersistsAndResetsAppearanceInReadOnlyMode() throws {
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        let directory = try makeTemporaryDirectory()
        let missingKeygenURL = directory.appending(path: "ssh-keygen")
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setSSHKeygenPath(missingKeygenURL.path)
        preferences.setReadOnlyModeEnabled(true)

        func makeModel() -> AppModel {
            AppModel(
                keyStore: SSHKeyStore(sshKeygenURL: missingKeygenURL),
                dependencies: AppModelDependencies(
                    keyStorage: RecordingSSHKeyStorage(),
                    configStorage: RecordingSSHConfigStorage(),
                    keyActions: RecordingFinderActions(),
                    preferences: AppPreferences(userDefaults: defaults)
                )
            )
        }

        let model = makeModel()
        XCTAssertTrue(model.isReadOnlyModeEnabled)
        XCTAssertEqual(model.appAppearance, .system)

        model.appAppearance = .light
        XCTAssertEqual(defaults.string(forKey: "appAppearance"), "light")
        XCTAssertEqual(makeModel().appAppearance, .light)

        model.appAppearance = .dark
        XCTAssertEqual(defaults.string(forKey: "appAppearance"), "dark")
        XCTAssertEqual(makeModel().appAppearance, .dark)

        model.appAppearance = .system
        XCTAssertNil(defaults.object(forKey: "appAppearance"))
        XCTAssertEqual(makeModel().appAppearance, .system)
    }

    @MainActor
    func testAppModelPersistsAppPresenceModeChange() throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        model.appPresenceMode = .menuBarOnly

        XCTAssertEqual(preferences.appPresenceMode, .menuBarOnly)
    }

    @MainActor
    func testReadOnlyModeBlocksKeyDeletionBeforeStorageMutation() async throws {
        let key = makeKeyItem(name: "id_ed25519")
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)
        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: FakeSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )
        model.selectedKeyID = key.id

        do {
            try await model.deleteSelectedKey()
            XCTFail("Expected deleteSelectedKey to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }

        XCTAssertEqual(model.notification?.message, L10n.text(ReadOnlyModeRestrictionError.unavailable.notificationMessage))
        XCTAssertEqual(model.notification?.kind, .warning)
    }

    @MainActor
    func testWorkspaceMutationRunnerRejectsReadOnlyMutationBeforeRunningBody() async throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)

        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        var didRunBody = false

        do {
            try await WorkspaceMutationRunner(model: model).runKeyMutation { _ in
                didRunBody = true
            }
            XCTFail("Expected read-only runner mutation to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }

        XCTAssertFalse(didRunBody)
        XCTAssertFalse(model.isLoadingKeys)
        XCTAssertEqual(model.activeKeyOperationCount, 0)
        XCTAssertEqual(model.notification?.kind, .warning)
    }

    @MainActor
    func testWorkspaceMutationRunnerKeepsLoadingFlagUntilConcurrentMutationsFinish() async throws {
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions()
            )
        )
        let runner = WorkspaceMutationRunner(model: model)

        let task1 = Task {
            try await runner.runKeyMutation(requiresWriteAccess: false) { _ in
                try await Task.sleep(nanoseconds: 80_000_000)
            }
        }
        let task2 = Task {
            try await runner.runKeyMutation(requiresWriteAccess: false) { _ in
                try await Task.sleep(nanoseconds: 80_000_000)
            }
        }

        try? await Task.sleep(nanoseconds: 20_000_000)

        XCTAssertTrue(model.isLoadingKeys)
        XCTAssertEqual(model.activeKeyOperationCount, 2)

        _ = try await task1.value
        _ = try await task2.value

        XCTAssertFalse(model.isLoadingKeys)
        XCTAssertEqual(model.activeKeyOperationCount, 0)
    }

    @MainActor
    func testReadOnlyModeBlocksConfigUpdateBeforeStorageMutation() async throws {
        let entry = makeConfigEntry(host: "prod", lineNumber: 1, fingerprint: "prod")
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)
        let model = AppModel(
            configEntries: [entry],
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )
        let request = SSHConfigHostSaveRequest(host: "prod", properties: [])

        do {
            try await model.updateConfigHost(entry, with: request)
            XCTFail("Expected updateConfigHost to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }

        XCTAssertEqual(model.notification?.message, L10n.text(ReadOnlyModeRestrictionError.unavailable.notificationMessage))
        XCTAssertEqual(model.notification?.kind, .warning)
    }

    @MainActor
    func testReadOnlyModeDoesNotDeleteOrRenameKeyFilesOnDisk() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let configURL = directory.appendingPathComponent("config")
        let originalConfig = "Host work\n    IdentityFile \(privateURL.path)\n"
        try originalConfig.write(to: configURL, atomically: true, encoding: .utf8)
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL, comment: "original")
        let key = try completePair(named: "id_ed25519", in: directory)
        let initialPrivateContents = try String(contentsOf: privateURL, encoding: .utf8)
        let initialPublicContents = try String(contentsOf: publicURL, encoding: .utf8)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)
        preferences.setSSHDirectoryPath(directory.path)
        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )
        model.selectedKeyID = key.id
        try await model.reloadConfigEntries(from: model.sshDirectoryPath)
        let originalEntries = model.configEntries

        do {
            try await model.deleteSelectedKey()
            XCTFail("Expected deleteSelectedKey to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }
        do {
            try await model.renameSelectedKey(to: "renamed_ed25519")
            XCTFail("Expected renameSelectedKey to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }

        XCTAssertTrue(fileManager.fileExists(atPath: privateURL.path))
        XCTAssertTrue(fileManager.fileExists(atPath: publicURL.path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("renamed_ed25519").path))
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appendingPathComponent("renamed_ed25519.pub").path))
        XCTAssertEqual(try String(contentsOf: privateURL, encoding: .utf8), initialPrivateContents)
        XCTAssertEqual(try String(contentsOf: publicURL, encoding: .utf8), initialPublicContents)
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), originalConfig)
        XCTAssertEqual(model.configEntries, originalEntries)
    }

    @MainActor
    func testReadOnlyModeDoesNotRewriteKeyFilesOnDisk() async throws {
        let directory = try makeTemporaryDirectory()
        let privateURL = directory.appendingPathComponent("id_ed25519")
        let publicURL = directory.appendingPathComponent("id_ed25519.pub")
        let invokedURL = directory.appendingPathComponent("ssh-keygen-invoked")
        let sshKeygenURL = try writePassphraseChangingSSHKeygenScript(
            in: directory,
            argumentsURL: invokedURL,
            inputURL: directory.appendingPathComponent("ssh-keygen-input")
        )
        try writePrivateKey(to: privateURL)
        try writePublicKey(to: publicURL, comment: "original")
        let key = try completePair(named: "id_ed25519", in: directory)
        let initialPrivateContents = try String(contentsOf: privateURL, encoding: .utf8)
        let initialPublicContents = try String(contentsOf: publicURL, encoding: .utf8)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)
        preferences.setSSHDirectoryPath(directory.path)
        let model = AppModel(
            keys: [key],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore(sshKeygenURL: sshKeygenURL)),
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )
        model.selectedKeyID = key.id

        do {
            try await model.updateSelectedKeyComment("changed")
            XCTFail("Expected updateSelectedKeyComment to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }
        do {
            try await model.changeSelectedKeyPassphrase(oldPassphrase: "old", newPassphrase: "new")
            XCTFail("Expected changeSelectedKeyPassphrase to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }

        XCTAssertEqual(try String(contentsOf: privateURL, encoding: .utf8), initialPrivateContents)
        XCTAssertEqual(try String(contentsOf: publicURL, encoding: .utf8), initialPublicContents)
        XCTAssertFalse(fileManager.fileExists(atPath: invokedURL.path))
    }

    @MainActor
    func testReadOnlyModeDoesNotRewriteSSHConfigOnDisk() async throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let originalConfig = """
        Host prod
            HostName prod.example.com
            User deploy

        Host staging
            HostName staging.example.com
            User deploy

        """
        try originalConfig.write(to: configURL, atomically: true, encoding: .utf8)
        let entries = try SSHConfigParser.loadEntries(from: directory.path)
        let prodEntry = try XCTUnwrap(entries.first { $0.host == "prod" })
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)
        preferences.setSSHDirectoryPath(directory.path)
        let model = AppModel(
            configEntries: entries,
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )
        model.selectedConfigEntryID = prodEntry.id

        do {
            try await model.addConfigHost(
                SSHConfigHostSaveRequest(host: "new-host", properties: [.init(name: "HostName", value: "new.example.com")])
            )
            XCTFail("Expected addConfigHost to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }
        do {
            try await model.updateConfigHost(
                prodEntry,
                with: SSHConfigHostSaveRequest(host: "prod", properties: [.init(name: "HostName", value: "changed.example.com")])
            )
            XCTFail("Expected updateConfigHost to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }
        do {
            try await model.deleteConfigHost(prodEntry)
            XCTFail("Expected deleteConfigHost to throw")
        } catch {
            XCTAssertEqual(error as? ReadOnlyModeRestrictionError, .unavailable)
        }

        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), originalConfig)
    }

    /// Creating the missing SSH config file is a NEW-file operation, so it
    /// stays allowed in read-only mode — the same rule as generating a key.
    /// The "Create Config" CTA is not read-only-gated in the UI; this test
    /// pins the model side to agree (PR #17 review round 6 audit: the
    /// mutation used to request write access, so the enabled button threw
    /// "Operation is unavailable" and the file was never created).
    @MainActor
    func testReadOnlyModeAllowsCreatingMissingConfigFile() async throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setReadOnlyModeEnabled(true)
        preferences.setSSHDirectoryPath(directory.path)
        let model = AppModel(
            configEntries: [],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.createEmptyConfigFile()

        XCTAssertTrue(fileManager.fileExists(atPath: configURL.path))
        XCTAssertEqual(model.notification?.message, L10n.text("Created SSH config file"))
        XCTAssertFalse(model.isConfigFileMissing)
    }

    func testGenerationChoicesFollowOnlyTheGenerationSynopsis() async throws {
        let directory = try makeTemporaryDirectory()
        let cases: [(String, [SSHKeyGenerationType]?)] = [
            ("rsa|ed25519-sk|ecdsa-sk|future", [.rsa]),
            ("mldsa44-ed25519 |\n  ed25519 | rsa | mldsa87-p384", [.ed25519, .rsa, .mldsa44, .mldsa87]),
            ("mldsa87-p384", [.mldsa87]),
            ("ecdsa-sk|ed25519-sk|future", []),
            ("ed25519||rsa", nil),
            ("key type", nil)
        ]
        for (index, example) in cases.enumerated() {
            let tool = try writeValidSSHKeygenScript(
                named: "tool-\(index)", in: directory, permissions: 0o755, types: example.0
            )
            let result = await ExternalToolValidator().status(for: .sshKeygen, path: tool.path)
            XCTAssertTrue(result.isAvailable)
            XCTAssertEqual(result.keyTypes, example.1, example.0)
        }
    }

    func testExperimentalMLDSAIsFilteredWithoutLosingClassicalTypes() async throws {
        let directory = try makeTemporaryDirectory()
        let tool = try writeValidSSHKeygenScript(
            named: "experimental", in: directory, permissions: 0o755,
            types: "ed25519|mldsa44-ed25519|rsa", stableMLDSA: false
        )
        let status = await ExternalToolValidator().status(for: .sshKeygen, path: tool.path)
        XCTAssertEqual(status.keyTypes, [.ed25519, .rsa])
    }

    @MainActor
    func testSystemHybridGenerationMatchesIndependentClientInventory() async throws {
        let directory = try makeTemporaryDirectory()
        // The paired system client gives an expectation independent of our help parser.
        let client = try await ProcessRunner.run(
            executableURL: URL(filePath: "/usr/bin/ssh"), arguments: ["-F", "/dev/null", "-Q", "key-plain"]
        )
        XCTAssertEqual(client.terminationStatus, 0)
        let algorithms = client.standardOutput.split(whereSeparator: \.isNewline).map(String.init)
        let status = await ExternalToolValidator().status(for: .sshKeygen, path: "/usr/bin/ssh-keygen")
        let types = try XCTUnwrap(status.keyTypes)
        let store = SSHKeyStore()
        for type in [SSHKeyGenerationType.mldsa44, .mldsa87] {
            let algorithm = "ssh-\(type.sshKeygenType)"
            XCTAssertEqual(types.contains(type), algorithms.contains(algorithm))
            guard algorithms.contains(algorithm) else { continue }
            let request = SSHKeyGenerationRequest(fileName: type.defaultFileName, keyType: type, comment: "test", passphrase: nil)
            let id = try await store.generateKey(request, in: directory.path)
            let pair = try XCTUnwrap(store.loadKeys(from: directory.path).completePairs.first { $0.id == id })
            XCTAssertEqual(pair.type, type.title)
            XCTAssertEqual(pair.comment, "test")
            XCTAssertTrue(try XCTUnwrap(pair.publicKeyLine).hasPrefix(algorithm + " "))
        }
    }

    @MainActor
    func testHybridPublicRecordsReloadIndependentlyOfGenerator() throws {
        let directory = try makeTemporaryDirectory()
        let store = SSHKeyStore(sshKeygenURL: directory.appending(path: "missing"))
        for type in [SSHKeyGenerationType.mldsa44, .mldsa87] {
            let algorithm = "ssh-\(type.sshKeygenType)"
            let header = Data([0, 0, 0, UInt8(algorithm.utf8.count)]) + Data(algorithm.utf8)
            try "\(algorithm) \(header.base64EncodedString()) test".write(
                to: directory.appending(path: type.defaultFileName + ".pub"), atomically: true, encoding: .utf8
            )
            let inventory = try store.loadKeys(from: directory.path)
            XCTAssertTrue(inventory.otherKeys.contains { $0.type == type.title && $0.comment == "test" })
        }
    }

    func testExternalToolValidatorReportsRealSSHKeygenAvailableWhenPresent() async throws {
        let sshKeygenPath = "/usr/bin/ssh-keygen"
        try XCTSkipIf(
            !fileManager.isExecutableFile(atPath: sshKeygenPath),
            "\(sshKeygenPath) is not available on this system"
        )

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: sshKeygenPath
        )

        assertExternalToolStatus(status, is: .available, path: sshKeygenPath)
    }

    func testExternalToolValidatorReportsAvailableExecutable() async throws {
        let directory = try makeTemporaryDirectory()
        let executableURL = try writeValidSSHKeygenScript(named: "ssh-keygen", in: directory, permissions: 0o755)

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: executableURL.path
        )

        assertExternalToolStatus(status, is: .available, path: executableURL.path)
    }

    func testExternalToolValidatorReportsMissingExecutable() async throws {
        let directory = try makeTemporaryDirectory()
        let missingPath = directory.appendingPathComponent("missing-ssh-keygen").path

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: missingPath
        )

        assertExternalToolStatus(status, is: .missing, path: missingPath)
    }

    func testExternalToolValidatorReportsNonExecutableFile() async throws {
        let directory = try makeTemporaryDirectory()
        let nonExecutableURL = try writeNoopScript(named: "ssh-keygen", in: directory, permissions: 0o644)

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: nonExecutableURL.path
        )

        assertExternalToolStatus(status, is: .notExecutable, path: nonExecutableURL.path)
    }

    func testExternalToolValidatorReportsDirectoryAsNonExecutable() async throws {
        let directory = try makeTemporaryDirectory()

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: directory.path
        )

        assertExternalToolStatus(status, is: .notExecutable, path: directory.path)
    }

    func testExternalToolValidatorRejectsExecutableThatIsNotSSHKeygen() async throws {
        let directory = try makeTemporaryDirectory()
        let executableURL = try writeEchoScript(
            named: "not-ssh-keygen",
            in: directory,
            output: "hello from another tool"
        )

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: executableURL.path
        )

        assertExternalToolStatus(status, is: .invalidBinary, path: executableURL.path)
    }

    func testExternalToolValidatorRejectsUsageOnlySpoof() async throws {
        let directory = try makeTemporaryDirectory()
        let executableURL = try writeEchoScript(
            named: "usage-only-ssh-keygen",
            in: directory,
            output: "usage: ssh-keygen ..."
        )

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: executableURL.path
        )

        assertExternalToolStatus(status, is: .invalidBinary, path: executableURL.path)
    }

    func testExternalToolValidatorRejectsHelpOnlySpoofWhenFunctionalProbeFails() async throws {
        let directory = try makeTemporaryDirectory()
        let executableURL = try writeHelpOnlySSHKeygenScript(named: "help-only-ssh-keygen", in: directory)

        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: executableURL.path
        )

        assertExternalToolStatus(status, is: .invalidBinary, path: executableURL.path)
    }

    @MainActor
    func testSSHKeygenRefreshDiscardsResultsAfterSameOrDifferentPathSelection() async throws {
        let directory = try makeTemporaryDirectory()
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setSSHKeygenPath(directory.appending(path: "missing").path)
        let model = AppModel(dependencies: AppModelDependencies(
            keyStorage: RecordingSSHKeyStorage(),
            configStorage: RecordingSSHConfigStorage(),
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))
        let originalPath = model.sshKeygenPath
        let otherPath = normalizedExternalToolPath(directory.appending(path: "new-ssh-keygen").path)

        // The probe will report a missing file. Publish the newer selection on
        // the main actor before the probe can resume, without timing a subprocess.
        for selection in [[originalPath], [otherPath, originalPath], [otherPath]] {
            let refresh = model.refreshSSHKeygenStatus()
            for path in selection {
                model.applyValidatedSSHKeygenStatus(.available(path))
            }
            await refresh.value
            let selectedPath = try XCTUnwrap(selection.last)
            assertExternalToolStatus(model.sshKeygenStatus, is: .available, path: selectedPath)
        }
    }

    @MainActor
    func testRefreshSupersedesPendingSelectionOfTheSameExecutable() async throws {
        let directory = try makeTemporaryDirectory()
        let tool = try writeValidSSHKeygenScript(named: "tool", in: directory, permissions: 0o755)
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setSSHKeygenPath(tool.path)
        let storage = RecordingSSHKeyStorage()
        let model = AppModel(dependencies: AppModelDependencies(
            keyStorage: storage, configStorage: RecordingSSHConfigStorage(),
            keyActions: SSHKeyFileActions(), preferences: preferences
        ))
        await model.refreshSSHKeygenStatus().value
        XCTAssertFalse(model.isCheckingSSHKeygen)

        let selection = Task.immediate { await model.setSSHKeygenPath(tool.path) }
        XCTAssertTrue(model.isCheckingSSHKeygen)
        let refresh = model.refreshSSHKeygenStatus()
        _ = await selection.value
        await refresh.value
        let updates = await storage.sshKeygenPathUpdatesSnapshot()
        XCTAssertTrue(updates.isEmpty)
        XCTAssertFalse(model.isCheckingSSHKeygen)
        XCTAssertEqual(model.sshKeygenStatus.keyTypes, [.ed25519, .rsa, .ecdsa])
    }

    @MainActor
    func testSetSSHKeygenPathPersistsStatusAndUpdatesKeyStorage() async throws {
        let directory = try makeTemporaryDirectory()
        let executableURL = try writeValidSSHKeygenScript(named: "custom-ssh-keygen", in: directory, permissions: 0o755)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(directory.path)
        let keyStorage = RecordingSSHKeyStorage()
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager),
                externalToolValidator: ExternalToolValidator(fileManager: fileManager)
            )
        )

        await model.setSSHKeygenPath(executableURL.path)

        let normalizedPath = normalizedExternalToolPath(executableURL.path)
        XCTAssertEqual(model.sshKeygenPath, normalizedPath)
        XCTAssertEqual(preferences.sshKeygenPath, normalizedPath)
        assertExternalToolStatus(model.sshKeygenStatus, is: .available, path: executableURL.path)
        XCTAssertEqual(model.sshKeygenStatus.keyTypes, [.ed25519, .rsa, .ecdsa])
        do {
            try await model.generateKey(.init(fileName: "unsupported", keyType: .mldsa44, comment: "", passphrase: nil))
            XCTFail("An unavailable type must be rejected before generation")
        } catch SSHKeyStoreError.unavailableKeyType {}
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appending(path: "unsupported").path))
        let updates = await keyStorage.sshKeygenPathUpdatesSnapshot()
        XCTAssertEqual(updates, [normalizedPath])
    }

    @MainActor
    func testSetSSHKeygenPathRejectsInvalidBinaryAndKeepsPreviousPath() async throws {
        let directory = try makeTemporaryDirectory()
        let invalidBinaryURL = try writeEchoScript(
            named: "not-ssh-keygen",
            in: directory,
            output: "hello from another tool"
        )
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(directory.path)
        let keyStorage = RecordingSSHKeyStorage()
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager),
                externalToolValidator: ExternalToolValidator(fileManager: fileManager)
            )
        )
        let previousPath = model.sshKeygenPath

        let selectionError = await model.setSSHKeygenPath(invalidBinaryURL.path)

        XCTAssertEqual(model.sshKeygenPath, previousPath)
        XCTAssertEqual(preferences.sshKeygenPath, previousPath)
        assertExternalToolStatus(model.sshKeygenStatus, is: .available, path: previousPath)
        XCTAssertTrue(selectionError?.message().contains(invalidBinaryURL.lastPathComponent) == true)
        let displayPath = ExternalToolPath.displayPath(for: invalidBinaryURL.path)
        let resource: LocalizedStringResource = "The file at \(displayPath) does not behave like ssh-keygen. Choose the real ssh-keygen binary in Settings."
        let warning = L10n.text(resource)
        XCTAssertEqual(selectionError?.message(), L10n.text("Path unchanged. \(warning)"))
        let localization = L10n(suiteName: suiteName)
        for language in ["en", "ru"] {
            localization.language = language
            let detail = localization.resolve(resource)
            XCTAssertEqual(selectionError?.message(using: localization), localization.resolve("Path unchanged. \(detail)"))
        }
        XCTAssertNil(model.notification)
        let updates = await keyStorage.sshKeygenPathUpdatesSnapshot()
        XCTAssertEqual(updates, [])
    }

    @MainActor
    func testResetSSHKeygenPathRestoresDefaultAndUpdatesKeyStorage() async throws {
        let directory = try makeTemporaryDirectory()
        let executableURL = try writeValidSSHKeygenScript(named: "custom-ssh-keygen", in: directory, permissions: 0o755)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHKeygenPath(executableURL.path)
        let keyStorage = RecordingSSHKeyStorage()
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager),
                externalToolValidator: ExternalToolValidator(fileManager: fileManager)
            )
        )

        await model.resetSSHKeygenPath()

        XCTAssertEqual(model.sshKeygenPath, ExternalTool.sshKeygen.defaultPath)
        XCTAssertEqual(preferences.sshKeygenPath, ExternalTool.sshKeygen.defaultPath)
        let updates = await keyStorage.sshKeygenPathUpdatesSnapshot()
        XCTAssertEqual(updates, [ExternalTool.sshKeygen.defaultPath])
    }

    @MainActor
    func testChangeSSHDirectoryPersistsPathAndReloadsKeysAndConfig() async throws {
        let directory = try makeTemporaryDirectory()
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directory.path)
        let keyStorage = RecordingSSHKeyStorage(
            inventoriesByPath: [
                normalizedPath: SSHKeyInventory(
                    completePairs: [makeKeyItem(name: "id_work", privateKeyPath: "\(normalizedPath)/id_work")],
                    otherKeys: []
                )
            ]
        )
        let configStorage = RecordingSSHConfigStorage(
            entriesByPath: [
                normalizedPath: [makeConfigEntry(host: "prod", lineNumber: 1, fingerprint: "prod")]
            ]
        )
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: configStorage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.changeSSHDirectory(to: directory.path)

        XCTAssertEqual(model.sshDirectoryPath, normalizedPath)
        XCTAssertEqual(preferences.sshDirectoryPath, normalizedPath)
        let loadedKeyPaths = await keyStorage.loadedPathsSnapshot()
        let loadedConfigPaths = await configStorage.loadedPathsSnapshot()
        XCTAssertEqual(loadedKeyPaths, [normalizedPath])
        XCTAssertEqual(loadedConfigPaths, [normalizedPath])
        XCTAssertEqual(model.keys.map(\.name), ["id_work"])
        XCTAssertEqual(model.configEntries.map(\.host), ["prod"])
        XCTAssertFalse(model.isChangingSSHDirectory)
    }

    @MainActor
    func testChangeSSHDirectoryIgnoresRepeatedSelection() async throws {
        let directory = try makeTemporaryDirectory()
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directory.path)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(normalizedPath)
        let keyStorage = RecordingSSHKeyStorage()
        let configStorage = RecordingSSHConfigStorage()
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: configStorage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        let selectionError = await model.changeSSHDirectory(to: directory.appending(path: "missing").path)
        let resource: LocalizedStringResource = "Couldn’t open the SSH directory. Choose a readable folder."
        XCTAssertEqual(selectionError?.message(), L10n.text(resource))
        let localization = L10n(suiteName: suiteName)
        for language in ["en", "ru"] {
            localization.language = language
            XCTAssertEqual(selectionError?.message(using: localization), localization.resolve(resource))
        }
        XCTAssertNil(model.notification)
        XCTAssertEqual(model.sshDirectoryPath, normalizedPath)
        XCTAssertEqual(preferences.sshDirectoryPath, normalizedPath)

        await model.changeSSHDirectory(to: directory.path)

        let loadedKeyPaths = await keyStorage.loadedPathsSnapshot()
        let loadedConfigPaths = await configStorage.loadedPathsSnapshot()
        XCTAssertEqual(loadedKeyPaths, [])
        XCTAssertEqual(loadedConfigPaths, [])
    }

    @MainActor
    func testChangeSSHDirectoryKeepsLatestStateWhenPreviousReloadFinishesLater() async throws {
        let slowDirectory = try makeTemporaryDirectory()
        let fastDirectory = try makeTemporaryDirectory()
        let slowPath = SSHWorkspacePath.normalizeDirectoryPath(slowDirectory.path)
        let fastPath = SSHWorkspacePath.normalizeDirectoryPath(fastDirectory.path)
        let keyStorage = RecordingSSHKeyStorage(
            inventoriesByPath: [
                slowPath: SSHKeyInventory(
                    completePairs: [makeKeyItem(name: "slow_key", privateKeyPath: "\(slowPath)/slow_key")],
                    otherKeys: []
                ),
                fastPath: SSHKeyInventory(
                    completePairs: [makeKeyItem(name: "fast_key", privateKeyPath: "\(fastPath)/fast_key")],
                    otherKeys: []
                )
            ],
            delaysByPath: [
                slowPath: 300_000_000
            ]
        )
        let configStorage = RecordingSSHConfigStorage(
            entriesByPath: [
                slowPath: [makeConfigEntry(host: "slow", lineNumber: 1, fingerprint: "slow")],
                fastPath: [makeConfigEntry(host: "fast", lineNumber: 1, fingerprint: "fast")]
            ],
            delaysByPath: [
                slowPath: 300_000_000
            ]
        )
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: configStorage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        let firstChange = Task {
            _ = await model.changeSSHDirectory(to: slowDirectory.path)
        }
        try await Task.sleep(nanoseconds: 30_000_000)
        let secondChange = Task {
            _ = await model.changeSSHDirectory(to: fastDirectory.path)
        }

        await firstChange.value
        await secondChange.value

        XCTAssertEqual(model.sshDirectoryPath, fastPath)
        XCTAssertEqual(model.keys.map(\.name), ["fast_key"])
        XCTAssertEqual(model.configEntries.map(\.host), ["fast"])
    }

    func testSSHWorkspaceValidatorRejectsMissingDirectory() {
        let path = "/tmp/ssh-keys-manager-tests/missing-\(UUID().uuidString)"

        XCTAssertThrowsError(try SSHWorkspaceValidator(fileManager: fileManager).validate(directoryPath: path)) { error in
            XCTAssertEqual(
                error as? SSHWorkspaceDirectoryError,
                .directoryMissing(SSHWorkspacePath.displayPath(for: path))
            )
        }
    }

    func testSSHWorkspaceValidatorRejectsFilePath() throws {
        let directory = try makeTemporaryDirectory()
        let fileURL = directory.appendingPathComponent("config")
        try "".write(to: fileURL, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try SSHWorkspaceValidator(fileManager: fileManager).validate(directoryPath: fileURL.path)) { error in
            XCTAssertEqual(
                error as? SSHWorkspaceDirectoryError,
                .notDirectory(SSHWorkspacePath.displayPath(for: fileURL.path))
            )
        }
    }

    func testSSHWorkspaceValidatorRejectsUnreadableDirectory() throws {
        let directory = try makeTemporaryDirectory()
        try fileManager.setAttributes([.posixPermissions: NSNumber(value: 0o000)], ofItemAtPath: directory.path)
        defer {
            try? fileManager.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: directory.path)
        }

        XCTAssertThrowsError(try SSHWorkspaceValidator(fileManager: fileManager).validate(directoryPath: directory.path)) { error in
            XCTAssertEqual(
                error as? SSHWorkspaceDirectoryError,
                .unreadable(SSHWorkspacePath.displayPath(for: directory.path))
            )
        }
    }

    @MainActor
    func testCreateEmptyConfigFileCreatesFileAndReloadsConfigState() async throws {
        let directory = try makeTemporaryDirectory()
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directory.path)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: SSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.changeSSHDirectory(to: directory.path)
        XCTAssertTrue(model.isConfigFileMissing)

        await model.createEmptyConfigFile()

        XCTAssertTrue(fileManager.fileExists(atPath: "\(normalizedPath)/config"))
        XCTAssertFalse(model.isConfigFileMissing)
        XCTAssertTrue(model.configEntries.isEmpty)
        XCTAssertNil(model.configErrorMessage)
    }

    func testSSHConfigDocumentCreateEmptyIfMissingCreatesLoadableEmptyDocument() throws {
        let directory = try makeTemporaryDirectory()

        try SSHConfigDocument.createEmptyIfMissing(inDirectory: directory.path)

        let document = try SSHConfigDocument.load(fromDirectory: directory.path)
        XCTAssertTrue(document.entries.isEmpty)
    }

    func testSSHConfigDocumentRenameIdentityFileReferencesRewritesAbsoluteTildeAndQuotedPaths() throws {
        let directory = try makeTemporaryDirectory()
        let configURL = directory.appendingPathComponent("config")
        let homeDirectory = FileManager.default.homeDirectoryForCurrentUser
        let originalPath = homeDirectory.appendingPathComponent(".ssh/id_ed25519").path
        let renamedPath = homeDirectory.appendingPathComponent(".ssh/prod_ed25519").path

        try """
        Host absolute
            IdentityFile \(originalPath)
        Host tilde
            IdentityFile ~/.ssh/id_ed25519
        Host quoted
            IdentityFile "\(originalPath)"
        Host quoted_tilde
            IdentityFile '~/.ssh/id_ed25519'
            IdentityFile=~/.ssh/id_ed25519
            identityfile  =  "\(originalPath)" # keep
        # comment \(originalPath)
        """.write(to: configURL, atomically: true, encoding: .utf8)

        var document = try SSHConfigDocument.load(fromDirectory: directory.path)
        XCTAssertTrue(document.renameIdentityFileReferences([originalPath: renamedPath]))
        try document.write(propertyIndentation: .default, backupLimit: 0)

        let updatedContents = try String(contentsOf: configURL, encoding: .utf8)
        XCTAssertTrue(updatedContents.contains("IdentityFile \(renamedPath)"))
        XCTAssertTrue(updatedContents.contains("IdentityFile ~/.ssh/prod_ed25519"))
        XCTAssertTrue(updatedContents.contains("IdentityFile \"\(renamedPath)\""))
        XCTAssertTrue(updatedContents.contains("IdentityFile '~/.ssh/prod_ed25519'"))
        XCTAssertTrue(updatedContents.contains("IdentityFile=~/.ssh/prod_ed25519"))
        XCTAssertTrue(updatedContents.contains("identityfile  =  \"\(renamedPath)\" # keep"))
        XCTAssertTrue(updatedContents.contains("# comment \(originalPath)"))
    }

    @MainActor
    func testAddConfigHostSelectsLastMatchingHostWhenDuplicateHostsExist() async throws {
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)

        let existingEntry = makeConfigEntry(host: "production", lineNumber: 1, fingerprint: "first")
        let addedEntry = makeConfigEntry(host: "production", lineNumber: 5, fingerprint: "second")
        let configStorage = RecordingAddSSHConfigStorage(loadEntriesResult: [existingEntry, addedEntry])

        let model = AppModel(
            configEntries: [existingEntry],
            dependencies: AppModelDependencies(
                keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
                configStorage: configStorage,
                keyActions: SSHKeyFileActions(),
                preferences: preferences
            )
        )

        try await model.addConfigHost(
            SSHConfigHostSaveRequest(
                host: "production",
                properties: [.init(name: "HostName", value: "new.example.com")]
            )
        )

        let addedHosts = await configStorage.addedHostsSnapshot()
        XCTAssertEqual(addedHosts, ["production"])
        XCTAssertEqual(model.selectedConfigEntryID, addedEntry.id)
    }

    @MainActor
    func testCreateEmptyConfigFilePreservesMissingStateWhenCreationFails() async throws {
        let directory = try makeTemporaryDirectory()
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: FailingCreateSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.changeSSHDirectory(to: directory.path)
        XCTAssertTrue(model.isConfigFileMissing)

        await model.createEmptyConfigFile()

        XCTAssertTrue(model.isConfigFileMissing)
        XCTAssertTrue(model.configEntries.isEmpty)
        XCTAssertNotNil(model.configErrorMessage)
        let reason = TestError.expectedFailure.localizedDescription
        XCTAssertEqual(model.configErrorMessage, L10n.text("Unable to create SSH config: \(reason)"))
    }

    @MainActor
    func testLoadIfNeededRetriesAfterKeyLoadFailure() async throws {
        let directory = try makeTemporaryDirectory()
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directory.path)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(normalizedPath)
        let keyStorage = FlakySSHKeyStorage(
            failureCountByPath: [normalizedPath: 1],
            inventoriesByPath: [
                normalizedPath: SSHKeyInventory(
                    completePairs: [makeKeyItem(name: "id_retry", privateKeyPath: "\(normalizedPath)/id_retry")],
                    otherKeys: []
                )
            ]
        )
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: keyStorage,
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.loadKeysIfNeeded()
        XCTAssertEqual(model.keys, [])
        XCTAssertNotNil(model.keyErrorMessage)

        await model.loadKeysIfNeeded()

        XCTAssertEqual(model.keys.map(\.name), ["id_retry"])
        XCTAssertNil(model.keyErrorMessage)
        let loadedKeyPaths = await keyStorage.loadedPathsSnapshot()
        XCTAssertEqual(loadedKeyPaths, [normalizedPath, normalizedPath])
    }

    @MainActor
    func testLoadIfNeededRetriesAfterConfigLoadFailure() async throws {
        let directory = try makeTemporaryDirectory()
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directory.path)
        let suiteName = "SSHKeyStoreTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        let preferences = AppPreferences(userDefaults: userDefaults)
        preferences.setSSHDirectoryPath(normalizedPath)
        let checker = RecordingSSHHostReachabilityChecker(
            resultsByHost: ["retry-host": .reachable]
        )
        let configStorage = FlakySSHConfigStorage(
            failureCountByPath: [normalizedPath: 1],
            entriesByPath: [
                normalizedPath: [makeConfigEntry(host: "retry-host", lineNumber: 1, fingerprint: "retry")]
            ]
        )
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: configStorage,
                hostReachabilityChecker: checker,
                keyActions: SSHKeyFileActions(),
                preferences: preferences,
                workspaceValidator: SSHWorkspaceValidator(fileManager: fileManager)
            )
        )

        await model.loadConfigIfNeeded()
        XCTAssertTrue(model.configEntries.isEmpty)
        XCTAssertNotNil(model.configErrorMessage)

        await model.loadConfigIfNeeded()

        try await waitUntil { @MainActor in
            !model.isCheckingConfigHosts
        }

        XCTAssertEqual(model.configEntries.map(\.host), ["retry-host"])
        XCTAssertNil(model.configErrorMessage)
        let loadedConfigPaths = await configStorage.loadedPathsSnapshot()
        XCTAssertEqual(loadedConfigPaths, [normalizedPath, normalizedPath])
    }

    private enum ExpectedExternalToolStatus {
        case available
        case missing
        case notExecutable
        case invalidBinary
    }

    private func assertExternalToolStatus(
        _ status: ExternalToolStatus,
        is expectedStatus: ExpectedExternalToolStatus,
        path: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let expectedPath = normalizedExternalToolPath(path)

        switch (status, expectedStatus) {
        case (.available(let path, _), .available),
             (.missing(let path), .missing),
             (.notExecutable(let path), .notExecutable),
             (.invalidBinary(let path), .invalidBinary):
            XCTAssertEqual(path, expectedPath, file: file, line: line)
        default:
            XCTFail("Expected \(expectedStatus), got \(status)", file: file, line: line)
        }
    }

    private func assertConfigReloadWarning(
        _ message: String?, after operation: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let expected = L10n.text("\(operation), but the list couldn’t reload. Choose Refresh Config to try again.")
        XCTAssertEqual(message, expected, file: file, line: line)
        XCTAssertTrue(message?.contains(L10n.text("Refresh Config")) == true, file: file, line: line)
    }

    private func normalizedExternalToolPath(_ path: String) -> String {
        ExternalToolPath.normalizeExecutablePath(
            path,
            defaultPath: ExternalTool.sshKeygen.defaultPath
        )
    }

    private var publicKeyData: String {
        var blob = Data([0, 0, 0, 11])
        blob.append(contentsOf: "ssh-ed25519".utf8)
        blob.append(contentsOf: [0, 0, 0, 32])
        blob.append(contentsOf: 0..<32)
        return blob.base64EncodedString()
    }

    @MainActor
    private func makeCopyModel(in directory: URL, pasteboard: NSPasteboard) throws -> AppModel {
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        return AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: SSHKeyFileActions(pasteboard: pasteboard),
                preferences: preferences
            )
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let temporaryPath = fileManager.temporaryDirectory.path
        let canonicalTemporaryPath: String
        if temporaryPath.hasPrefix("/var/") {
            canonicalTemporaryPath = "/private\(temporaryPath)"
        } else {
            canonicalTemporaryPath = temporaryPath
        }

        let directory = URL(fileURLWithPath: canonicalTemporaryPath, isDirectory: true).appendingPathComponent(
            "SSHKeyStoreTests-\(UUID().uuidString)",
            isDirectory: true
        )
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        temporaryDirectories.append(directory)
        return directory
    }

    private func configBackupURL(for configURL: URL, index: Int) -> URL {
        configURL.deletingLastPathComponent()
            .appendingPathComponent("\(configURL.lastPathComponent).backup.\(index)")
    }

    private func writePublicKey(
        to url: URL,
        type: String = "ssh-ed25519",
        comment: String = "test@example.com"
    ) throws {
        try "\(type) \(publicKeyData) \(comment)\n".write(to: url, atomically: true, encoding: .utf8)
    }

    private func writePrivateKey(
        to url: URL,
        marker: String = "-----BEGIN OPENSSH PRIVATE KEY-----",
        body: String = "private-key-data"
    ) throws {
        let endMarker = marker.replacingOccurrences(of: "BEGIN", with: "END")
        try "\(marker)\n\(body)\n\(endMarker)\n".write(to: url, atomically: true, encoding: .utf8)
    }

    private func writeCompletePair(named name: String, in directory: URL) throws {
        try writePrivateKey(to: directory.appendingPathComponent(name))
        try writePublicKey(to: directory.appendingPathComponent("\(name).pub"))
    }

    private func writeNoopScript(named name: String, in directory: URL, permissions: Int) throws -> URL {
        let scriptURL = directory.appendingPathComponent(name)
        try """
        #!/bin/sh
        if [ "$1" = "-?" ]; then
            echo 'usage: ssh-keygen [-q] [-t ed25519]' >&2
            exit 1
        fi
        exit 0
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: permissions)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func writeEchoScript(named name: String, in directory: URL, output: String) throws -> URL {
        let scriptURL = directory.appendingPathComponent(name)
        try """
        #!/bin/sh
        echo "\(output)"
        exit 0
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: 0o755)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func writeValidSSHKeygenScript(
        named name: String, in directory: URL, permissions: Int,
        types: String = "ecdsa | ecdsa-sk | ed25519 | ed25519-sk | rsa",
        stableMLDSA: Bool = true
    ) throws -> URL {
        let scriptURL = directory.appendingPathComponent(name)
        try """
        #!/bin/sh
        if [ "$1" = "-?" ]; then
            cat >&2 <<'EOF'
        usage: ssh-keygen [-q] [-a rounds] [-b bits] [-C comment] [-f output_keyfile]
                          [-m format] [-N new_passphrase] [-O option]
                          [-t \(types)]
               ssh-keygen -p [-a rounds] [-f keyfile] [-m format] [-N new_passphrase]
               ssh-keygen -y [-f input_keyfile]
               ssh-keygen -l [-v] [-f input_keyfile]
               ssh-keygen -B [-f input_keyfile]
               ssh-keygen -F hostname [-lv] [-f known_hosts_file]
               ssh-keygen -R hostname [-f known_hosts_file]
               ssh-keygen -Y sign [-t ecdsa] -f key_file -n namespace file
        EOF
            exit 1
        fi
        if [ "$1" = "-l" ] && [ "$2" = "-E" ]; then
            cat >/dev/null
            echo '256 SHA256:kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk no comment (ED25519)'
            if \(stableMLDSA); then
                echo '512 SHA256:K0exrTXTlrARMpWvW1gwoXm5qjg6raT7wj/FkryWUps no comment (MLDSA44-ED25519)'
            else
                exit 1
            fi
            exit 0
        fi
        if [ "$1" = "-l" ] && [ "$2" = "-f" ] && [ "$3" = "/dev/null" ]; then
            echo '/dev/null is not a public key file.' >&2
            exit 255
        fi
        exit 0
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: permissions)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func writeHelpOnlySSHKeygenScript(named name: String, in directory: URL) throws -> URL {
        let scriptURL = directory.appendingPathComponent(name)
        try """
        #!/bin/sh
        if [ "$1" = "-?" ]; then
            cat >&2 <<'EOF'
        usage: ssh-keygen [-q] [-a rounds] [-b bits] [-C comment] [-f output_keyfile]
                          [-m format] [-N new_passphrase] [-O option]
                          [-t ecdsa | ecdsa-sk | ed25519 | ed25519-sk | rsa]
               ssh-keygen -p [-a rounds] [-f keyfile] [-m format] [-N new_passphrase]
               ssh-keygen -y [-f input_keyfile]
               ssh-keygen -l [-v] [-f input_keyfile]
               ssh-keygen -B [-f input_keyfile]
               ssh-keygen -F hostname [-lv] [-f known_hosts_file]
               ssh-keygen -R hostname [-f known_hosts_file]
               ssh-keygen -Y sign -f key_file -n namespace file
        EOF
            exit 1
        fi
        echo 'unexpected probe' >&2
        exit 0
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: 0o755)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func writeFailingSSHKeygenScript(in directory: URL, createConcurrentFile: Bool = false) throws -> URL {
        let scriptURL = directory.appendingPathComponent("failing-ssh-keygen")
        try """
        #!/bin/sh
        if [ "$1" = "-?" ]; then
            cat >&2 <<'EOF'
        usage: ssh-keygen [-q] [-a rounds] [-b bits] [-C comment] [-f output_keyfile]
                          [-m format] [-N new_passphrase] [-O option]
                          [-t ecdsa | ecdsa-sk | ed25519 | ed25519-sk | rsa]
               ssh-keygen -p [-a rounds] [-f keyfile] [-m format] [-N new_passphrase]
               ssh-keygen -y [-f input_keyfile]
               ssh-keygen -l [-v] [-f input_keyfile]
               ssh-keygen -B [-f input_keyfile]
               ssh-keygen -F hostname [-lv] [-f known_hosts_file]
               ssh-keygen -R hostname [-f known_hosts_file]
               ssh-keygen -Y sign -f key_file -n namespace file
        EOF
            exit 1
        fi
        if [ "$1" = "-l" ] && [ "$2" = "-f" ] && [ "$3" = "/dev/null" ]; then
            echo '/dev/null is not a public key file.' >&2
            exit 255
        fi
        while [ "$#" -gt 0 ]; do
            if [ "$1" = "-f" ]; then
                shift
                touch "$1"
                touch "$1.pub"
            fi
            shift
        done
        if [ "\(createConcurrentFile)" = "true" ]; then
            printf 'independent' > '\(directory.path)/concurrent'
        fi
        echo "simulated failure" >&2
        exit 1
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: 0o755)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func writePassphraseChangingSSHKeygenScript(in directory: URL, argumentsURL: URL, inputURL: URL) throws -> URL {
        let scriptURL = directory.appendingPathComponent("passphrase-ssh-keygen")
        try """
        #!/bin/sh
        if [ "$1" = "-?" ]; then
            cat >&2 <<'EOF'
        usage: ssh-keygen [-q] [-a rounds] [-b bits] [-C comment] [-f output_keyfile]
                          [-m format] [-N new_passphrase] [-O option]
                          [-t ecdsa | ecdsa-sk | ed25519 | ed25519-sk | rsa]
               ssh-keygen -p [-a rounds] [-f keyfile] [-m format] [-N new_passphrase]
               ssh-keygen -y [-f input_keyfile]
               ssh-keygen -l [-v] [-f input_keyfile]
               ssh-keygen -B [-f input_keyfile]
               ssh-keygen -F hostname [-lv] [-f known_hosts_file]
               ssh-keygen -R hostname [-f known_hosts_file]
               ssh-keygen -Y sign -f key_file -n namespace file
        EOF
            exit 1
        fi
        if [ "$1" = "-l" ] && [ "$2" = "-f" ] && [ "$3" = "/dev/null" ]; then
            echo '/dev/null is not a public key file.' >&2
            exit 255
        fi
        printf '%s\\n' "$@" > '\(argumentsURL.path)'
        IFS= read -r old_passphrase || old_passphrase=''
        IFS= read -r new_passphrase || new_passphrase=''
        IFS= read -r confirm_passphrase || confirm_passphrase=''
        printf '%s\\n%s\\n%s\\n' "$old_passphrase" "$new_passphrase" "$confirm_passphrase" > '\(inputURL.path)'
        exit 0
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: 0o755)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func writeGeneratingSSHKeygenScript(in directory: URL, argumentsURL: URL, inputURL: URL) throws -> URL {
        let scriptURL = directory.appendingPathComponent("generate-ssh-keygen")
        try """
        #!/bin/sh
        if [ "$1" = "-?" ]; then
            cat >&2 <<'EOF'
        usage: ssh-keygen [-q] [-a rounds] [-b bits] [-C comment] [-f output_keyfile]
                          [-m format] [-N new_passphrase] [-O option]
                          [-t ecdsa | ecdsa-sk | ed25519 | ed25519-sk | rsa]
               ssh-keygen -p [-a rounds] [-f keyfile] [-m format] [-N new_passphrase]
               ssh-keygen -y [-f input_keyfile]
               ssh-keygen -l [-v] [-f input_keyfile]
               ssh-keygen -B [-f input_keyfile]
               ssh-keygen -F hostname [-lv] [-f known_hosts_file]
               ssh-keygen -R hostname [-f known_hosts_file]
               ssh-keygen -Y sign -f key_file -n namespace file
        EOF
            exit 1
        fi
        if [ "$1" = "-l" ] && [ "$2" = "-f" ] && [ "$3" = "/dev/null" ]; then
            echo '/dev/null is not a public key file.' >&2
            exit 255
        fi
        if [ "$1" = "-y" ]; then exec /usr/bin/ssh-keygen "$@"; fi
        printf '%s\\n' "$@" > '\(argumentsURL.path)'
        key_type="$3"
        output_path=''
        while [ "$#" -gt 0 ]; do
            if [ "$1" = "-f" ]; then
                shift
                output_path="$1"
                break
            fi
            shift
        done
        IFS= read -r passphrase || passphrase=''
        IFS= read -r confirm_passphrase || confirm_passphrase=''
        printf '%s\\n%s\\n' "$passphrase" "$confirm_passphrase" > '\(inputURL.path)'
        /usr/bin/ssh-keygen -q -t ed25519 -N '' -f "$output_path" || exit 1
        # fixture output
        exit 0
        """.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: 0o755)],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func completePair(named name: String, in directory: URL) throws -> SSHKeyItem {
        let inventory = try SSHKeyStore().loadKeys(from: directory.path)
        return try XCTUnwrap(inventory.completePairs.first { $0.name == name })
    }

    private func publicKey(named name: String, in directory: URL) throws -> SSHKeyItem {
        let inventory = try SSHKeyStore().loadKeys(from: directory.path)
        return try XCTUnwrap(inventory.otherKeys.first { $0.name == name && $0.kind == .publicKey })
    }

    private func privateKey(named name: String, in directory: URL) throws -> SSHKeyItem {
        let inventory = try SSHKeyStore().loadKeys(from: directory.path)
        return try XCTUnwrap(inventory.otherKeys.first { $0.name == name && $0.kind == .privateKey })
    }

    private func configEntry(named host: String, in contents: String, configPath: String = "/tmp/config") throws -> SSHConfigEntry {
        let snapshot = SSHConfigParser.parseDocument(contents, configPath: configPath)
        return try XCTUnwrap(snapshot.entries.first { $0.host == host })
    }

    private func deleteConfigEntry(
        _ entry: SSHConfigEntry,
        from contents: String,
        configPath: String = "/tmp/config"
    ) throws -> String {
        try SSHConfigWriter.deleteHost(entry: entry, from: contents, configPath: configPath)
    }

    private func makeConfigEntry(host: String, lineNumber: Int, fingerprint: String) -> SSHConfigEntry {
        SSHConfigEntry(
            id: "/tmp/config:\(lineNumber):\(host)",
            host: host,
            lineNumber: lineNumber,
            fields: [
                SSHConfigField(id: "\(lineNumber):host", name: "Host", value: host, normalizedName: "host")
            ],
            sourceFingerprint: fingerprint
        )
    }

    private func makeSearchableConfigEntry(
        hostName: String,
        host: String,
        identityFile: String?,
        user: String?,
        port: String? = nil
    ) -> SSHConfigEntry {
        var fields: [SSHConfigField] = [
            SSHConfigField(id: "1:host", name: "Host", value: host, normalizedName: "host"),
            SSHConfigField(id: "2:hostname", name: "HostName", value: hostName, normalizedName: "hostname"),
        ]

        if let identityFile {
            fields.append(
                SSHConfigField(id: "3:identityfile", name: "IdentityFile", value: identityFile, normalizedName: "identityfile")
            )
        }

        var fieldIndex = 4
        if let user {
            fields.append(
                SSHConfigField(id: "\(fieldIndex):user", name: "User", value: user, normalizedName: "user")
            )
            fieldIndex += 1
        }

        if let port {
            fields.append(
                SSHConfigField(id: "\(fieldIndex):port", name: "Port", value: port, normalizedName: "port")
            )
        }

        return SSHConfigEntry(
            id: "/tmp/config:1:\(host)",
            host: host,
            fields: fields,
            sourceFingerprint: host
        )
    }

    private func makeKeyItem(
        name: String,
        kind: SSHKeyKind = .completePair,
        publicKeyPath: String? = nil,
        privateKeyPath: String? = nil
    ) -> SSHKeyItem {
        let resolvedPrivateKeyPath: String? = switch kind {
        case .completePair, .privateKey:
            privateKeyPath ?? "/tmp/\(name)"
        case .publicKey:
            privateKeyPath
        }
        let resolvedPublicKeyPath: String? = if let publicKeyPath {
            publicKeyPath
        } else {
            switch kind {
            case .completePair:
                "/tmp/\(name).pub"
            case .privateKey:
                nil
            case .publicKey:
                "/tmp/\(name)"
            }
        }
        let resolvedFilePath = resolvedPrivateKeyPath ?? resolvedPublicKeyPath ?? "/tmp/\(name)"

        return SSHKeyItem(
            id: resolvedFilePath,
            name: name,
            publicKeyPath: resolvedPublicKeyPath,
            privateKeyPath: resolvedPrivateKeyPath,
            filePath: resolvedFilePath,
            kind: kind,
            type: "ED25519",
            fingerprint: "SHA256:test",
            comment: "test@example.com",
            createdAt: .now,
            isPassphraseProtected: false
        )
    }

    @MainActor
    private func waitUntil(
        timeoutNanoseconds: UInt64 = 1_500_000_000,
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let deadline = DispatchTime.now().uptimeNanoseconds + timeoutNanoseconds

        while !condition() {
            if DispatchTime.now().uptimeNanoseconds >= deadline {
                XCTFail("Timed out while waiting for condition")
                return
            }

            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

private enum TestError: Error, Equatable {
    case expectedFailure
}

private actor FakeSSHConfigStorage: SSHConfigStorageManaging {
    private let loadEntriesResult: [SSHConfigEntry]?
    private(set) var deletedHosts: [String] = []
    private let saveDirectory: URL?

    init(loadEntriesResult: [SSHConfigEntry]?, saveDirectory: URL? = nil) {
        self.loadEntriesResult = loadEntriesResult
        self.saveDirectory = saveDirectory
    }

    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        guard let loadEntriesResult else { throw CocoaError(.fileReadNoPermission) }
        return loadEntriesResult
    }

    func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        switch mutation {
        case .delete(let entry):
            let deletedHost = await MainActor.run { entry.host }
            deletedHosts.append(deletedHost)
        case .add, .update:
            guard let saveDirectory, SSHWorkspacePath.normalizeDirectoryPath(saveDirectory.path) == directoryPath else {
                XCTFail("Unexpected config mutation: \(mutation)")
                return
            }
            try await SSHConfigStorage().apply(
                mutation, inDirectory: directoryPath, propertyIndentation: propertyIndentation, backupLimit: backupLimit
            )
        }
    }

    func createEmptyConfig(inDirectory directoryPath: String) async throws {
        XCTFail("createEmptyConfig should not be called")
    }
}

private actor RecordingAddSSHConfigStorage: SSHConfigStorageManaging {
    private let loadEntriesResult: [SSHConfigEntry]
    private(set) var addedHosts: [String] = []

    init(loadEntriesResult: [SSHConfigEntry]) {
        self.loadEntriesResult = loadEntriesResult
    }

    func addedHostsSnapshot() -> [String] {
        addedHosts
    }

    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        loadEntriesResult
    }

    func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        switch mutation {
        case .add(let request):
            let addedHost = await MainActor.run { request.trimmedHost }
            addedHosts.append(addedHost)
        case .update, .delete:
            XCTFail("Unexpected config mutation: \(mutation)")
        }
    }

    func createEmptyConfig(inDirectory directoryPath: String) async throws {
        XCTFail("createEmptyConfig should not be called")
    }
}

private actor FakeSSHKeyStorage: SSHKeyStorageManaging {
    let renameError: Error?
    let duplicateError: Error?

    init(renameError: Error? = nil, duplicateError: Error? = nil) {
        self.renameError = renameError
        self.duplicateError = duplicateError
    }

    func loadKeys(from directoryPath: String) async throws -> SSHKeyInventory {
        SSHKeyInventory(completePairs: [], otherKeys: [])
    }

    func publicKeyContents(for key: SSHKeyItem) async throws -> String {
        XCTFail("publicKeyContents should not be called")
        return ""
    }

    func privateKeyContents(for key: SSHKeyItem) async throws -> String {
        XCTFail("privateKeyContents should not be called")
        return ""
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
        if let renameError {
            throw renameError
        }

        return SSHKeyRenameResult(
            keyID: "/tmp/\(newName)",
            pathReplacements: [:]
        )
    }

    func duplicate(_ key: SSHKeyItem, to newName: String) async throws -> SSHKeyItem.ID {
        if let duplicateError {
            throw duplicateError
        }

        return "/tmp/\(newName)"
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

private actor FailingCreateSSHConfigStorage: SSHConfigStorageManaging {
    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        let configPath = "\(directoryPath)/config"
        throw SSHConfigLoadError.fileMissing(path: configPath)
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
        throw TestError.expectedFailure
    }
}

private actor FailingRenameIdentitySSHConfigStorage: SSHConfigStorageManaging {
    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        XCTFail("loadEntries should not be called")
        return []
    }

    func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        XCTFail("apply should not be called")
    }

    func renameIdentityFileReferences(
        _ replacements: [String: String],
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        throw TestError.expectedFailure
    }

    func createEmptyConfig(inDirectory directoryPath: String) async throws {
        XCTFail("createEmptyConfig should not be called")
    }
}

private actor RecordingSSHConfigStorage: SSHConfigStorageManaging {
    private(set) var entriesByPath: [String: [SSHConfigEntry]]
    private let delaysByPath: [String: UInt64]
    private(set) var loadedPaths: [String] = []

    init(
        entriesByPath: [String: [SSHConfigEntry]] = [:],
        delaysByPath: [String: UInt64] = [:]
    ) {
        self.entriesByPath = entriesByPath
        self.delaysByPath = delaysByPath
    }

    func loadedPathsSnapshot() -> [String] {
        loadedPaths
    }

    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        loadedPaths.append(directoryPath)

        if let delay = delaysByPath[directoryPath] {
            try? await Task.sleep(nanoseconds: delay)
        }

        return entriesByPath[directoryPath] ?? []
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
        entriesByPath[directoryPath] = []
    }
}

private nonisolated final class RecordingSSHHostReachabilityChecker: @unchecked Sendable, SSHHostReachabilityChecking {
    private let resultsByHost: [String: SSHHostReachabilityCheckResult]
    private let delaysByHost: [String: UInt64]
    private let lock = NSLock()
    private var checkedTargets: [SSHHostReachabilityTarget] = []

    init(
        resultsByHost: [String: SSHHostReachabilityCheckResult] = [:],
        delaysByHost: [String: UInt64] = [:]
    ) {
        self.resultsByHost = resultsByHost
        self.delaysByHost = delaysByHost
    }

    func checkedTargetsSnapshot() -> [SSHHostReachabilityTarget] {
        lock.lock()
        defer { lock.unlock() }
        return checkedTargets
    }

    func check(target: SSHHostReachabilityTarget, timeout: Duration) async -> SSHHostReachabilityCheckResult {
        appendCheckedTarget(target)

        if let delay = delaysByHost[target.host] {
            try? await Task.sleep(nanoseconds: delay)
        }

        return resultsByHost[target.host] ?? .reachable
    }

    private func appendCheckedTarget(_ target: SSHHostReachabilityTarget) {
        lock.lock()
        defer { lock.unlock() }
        checkedTargets.append(target)
    }
}

private actor FlakySSHConfigStorage: SSHConfigStorageManaging {
    private var failureCountByPath: [String: Int]
    private let entriesByPath: [String: [SSHConfigEntry]]
    private(set) var loadedPaths: [String] = []

    init(
        failureCountByPath: [String: Int],
        entriesByPath: [String: [SSHConfigEntry]]
    ) {
        self.failureCountByPath = failureCountByPath
        self.entriesByPath = entriesByPath
    }

    func loadedPathsSnapshot() -> [String] {
        loadedPaths
    }

    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        loadedPaths.append(directoryPath)

        if let remainingFailures = failureCountByPath[directoryPath], remainingFailures > 0 {
            failureCountByPath[directoryPath] = remainingFailures - 1
            throw TestError.expectedFailure
        }

        return entriesByPath[directoryPath] ?? []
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

private actor RecordingSSHKeyStorage: SSHKeyStorageManaging {
    private let inventoriesByPath: [String: SSHKeyInventory]
    private let delaysByPath: [String: UInt64]
    private(set) var loadedPaths: [String] = []
    private(set) var sshKeygenPathUpdates: [String] = []

    init(
        inventoriesByPath: [String: SSHKeyInventory] = [:],
        delaysByPath: [String: UInt64] = [:]
    ) {
        self.inventoriesByPath = inventoriesByPath
        self.delaysByPath = delaysByPath
    }

    func loadedPathsSnapshot() -> [String] {
        loadedPaths
    }

    func sshKeygenPathUpdatesSnapshot() -> [String] {
        sshKeygenPathUpdates
    }

    func updateSSHKeygenPath(_ path: String) async {
        sshKeygenPathUpdates.append(path)
    }

    func loadKeys(from directoryPath: String) async throws -> SSHKeyInventory {
        loadedPaths.append(directoryPath)

        if let delay = delaysByPath[directoryPath] {
            try? await Task.sleep(nanoseconds: delay)
        }

        return inventoriesByPath[directoryPath] ?? SSHKeyInventory(completePairs: [], otherKeys: [])
    }

    func publicKeyContents(for key: SSHKeyItem) async throws -> String {
        XCTFail("publicKeyContents should not be called")
        return ""
    }

    func privateKeyContents(for key: SSHKeyItem) async throws -> String {
        XCTFail("privateKeyContents should not be called")
        return ""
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

private actor FlakySSHKeyStorage: SSHKeyStorageManaging {
    private var failureCountByPath: [String: Int]
    private let inventoriesByPath: [String: SSHKeyInventory]
    private(set) var loadedPaths: [String] = []

    init(
        failureCountByPath: [String: Int],
        inventoriesByPath: [String: SSHKeyInventory]
    ) {
        self.failureCountByPath = failureCountByPath
        self.inventoriesByPath = inventoriesByPath
    }

    func loadedPathsSnapshot() -> [String] {
        loadedPaths
    }

    func loadKeys(from directoryPath: String) async throws -> SSHKeyInventory {
        loadedPaths.append(directoryPath)

        if let remainingFailures = failureCountByPath[directoryPath], remainingFailures > 0 {
            failureCountByPath[directoryPath] = remainingFailures - 1
            throw TestError.expectedFailure
        }

        return inventoriesByPath[directoryPath] ?? SSHKeyInventory(completePairs: [], otherKeys: [])
    }

    func publicKeyContents(for key: SSHKeyItem) async throws -> String {
        XCTFail("publicKeyContents should not be called")
        return ""
    }

    func privateKeyContents(for key: SSHKeyItem) async throws -> String {
        XCTFail("privateKeyContents should not be called")
        return ""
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

/// Freezes the sidebar toolbar width-mode threshold (phase 6 backlog): below
/// 280pt the toolbar switches to the Mail-style pull-down, at 280pt and above
/// it shows the full wide cluster. Both areas share the same rule.
final class SidebarToolbarWidthModeTests: XCTestCase {
    func testWideModeThresholdIsFrozenAt280() {
        XCTAssertEqual(AppModel.sidebarToolbarWideMinimumWidth, 280)
    }

    func testWidthModeBoundary() {
        XCTAssertFalse(AppModel.isSidebarToolbarWide(200))
        XCTAssertFalse(AppModel.isSidebarToolbarWide(279))
        XCTAssertTrue(AppModel.isSidebarToolbarWide(280))
        XCTAssertTrue(AppModel.isSidebarToolbarWide(320))
        XCTAssertTrue(AppModel.isSidebarToolbarWide(480))
    }
}

extension SSHKeyStoreTests {
    @MainActor
    func testRevealConfigSelectsFileOrOpensFolderBasedOnCurrentDiskState() throws {
        let directory = try makeTemporaryDirectory()
        let config = directory.appendingPathComponent("config")
        let suite = "SSHKeyStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        let actions = RecordingFinderActions()
        let model = AppModel(
            dependencies: AppModelDependencies(
                keyStorage: RecordingSSHKeyStorage(),
                configStorage: RecordingSSHConfigStorage(),
                keyActions: actions,
                preferences: preferences
            )
        )

        let workspacePath = model.sshDirectoryPath
        model.revealConfigInFinder()
        XCTAssertEqual(actions.openedDirectories, [workspacePath])
        XCTAssertTrue(actions.revealedFiles.isEmpty)

        try Data().write(to: config)
        model.revealConfigInFinder()
        XCTAssertEqual(actions.openedDirectories, [workspacePath])
        XCTAssertEqual(actions.revealedFiles, [workspacePath + "/config"])
    }
}

private final class RecordingFinderActions: SSHKeyActionHandling {
    var openedDirectories: [String] = []
    var revealedFiles: [String] = []

    func openDirectory(atPath path: String) { openedDirectories.append(path) }
    func reveal(fileAtPath path: String) { revealedFiles.append(path) }
    func reveal(_ key: SSHKeyItem) { XCTFail("Unexpected key reveal") }
    func copyToPasteboard(_ contents: String) -> Bool { false }
    func copySensitiveToPasteboard(_ contents: String, clearAfter seconds: TimeInterval) -> Bool { false }
}
