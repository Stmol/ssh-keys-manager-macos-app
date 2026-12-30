import XCTest
@testable import SSH_Keys_Manager

@MainActor
final class OnePasswordAgentTests: XCTestCase {
    private let fileManager = FileManager.default
    private var directory: URL!

    private let serverKey = SSHAgentKey(name: "My Server", algorithm: "ssh-ed25519", encodedKey: "AAAAC3NzaC1lZDI1NTE5AAAAIAAA")
    private let otherKey = SSHAgentKey(name: "My Server", algorithm: "ssh-ed25519", encodedKey: "AAAAC3NzaC1lZDI1NTE5AAAAIBBB")

    override func setUp() async throws {
        directory = fileManager.temporaryDirectory.appending(path: "OnePasswordAgentTests-\(UUID().uuidString)")
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? fileManager.removeItem(at: directory)
    }

    func testLoadKeysAsksTheGivenAgentAndSkipsInvalidLines() async throws {
        let socket = try makeFile("agent.sock", contents: "")
        let sshAdd = try makeScript("""
        [ "$1" = "-L" ] && [ "$SSH_AUTH_SOCK" = "\(socket.path)" ] || exit 2
        echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBB Zeta - web"
        echo "not a key"
        echo "\(serverKey.publicKeyLine)"
        """)

        let keys = await OnePasswordAgent(socketURL: socket, sshAddURL: sshAdd).loadKeys()

        XCTAssertEqual(keys.map(\.name), ["My Server", "Zeta - web"])
        XCTAssertEqual(keys.first, serverKey)
    }

    func testLoadKeysIsEmptyWhenAgentIsMissingOrFails() async throws {
        let sshAdd = try makeScript("echo \"\(serverKey.publicKeyLine)\"; exit 1")
        let socket = try makeFile("agent.sock", contents: "")

        let missing = await OnePasswordAgent(socketURL: directory.appending(path: "none"), sshAddURL: sshAdd).loadKeys()
        let failing = await OnePasswordAgent(socketURL: socket, sshAddURL: sshAdd).loadKeys()

        XCTAssertTrue(missing.isEmpty)
        XCTAssertTrue(failing.isEmpty)
    }

    func testFileNamesAreSafeAndUniquePerKey() {
        let unsafe = SSHAgentKey(name: "../../Évil / #1", algorithm: "ssh-ed25519", encodedKey: "AAAA")
        let unnamed = SSHAgentKey(name: "سرور", algorithm: "ssh-ed25519", encodedKey: "AAAA")

        XCTAssertTrue(serverKey.fileName.hasPrefix("my-server-"))
        XCTAssertNotEqual(serverKey.fileName, otherKey.fileName)
        XCTAssertNotNil(unsafe.fileName.wholeMatch(of: /[a-z0-9-]+\.pub/))
        XCTAssertTrue(unnamed.fileName.hasPrefix("key-"))
    }

    func testIdentityFileValueIsQuotedOnlyWhenPathHasSpaces() {
        let plain = OnePasswordAgent.identityFileValue(for: serverKey, inDirectory: "~/.ssh")
        let spaced = OnePasswordAgent.identityFileValue(for: serverKey, inDirectory: "/tmp/my keys")

        XCTAssertEqual(plain, "~/.ssh/1password/\(serverKey.fileName)")
        XCTAssertEqual(spaced, "\"/tmp/my keys/1password/\(serverKey.fileName)\"")
    }

    func testSavePublicKeysCanRepeatButNeverReplacesAnotherKey() async throws {
        let agent = OnePasswordAgent()
        try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
        try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
        XCTAssertEqual(try String(contentsOf: publicKeyURL(serverKey), encoding: .utf8), serverKey.publicKeyLine + "\n")

        let conflicting = otherKey.publicKeyLine + "\n"
        try Data(conflicting.utf8).write(to: publicKeyURL(serverKey))
        do {
            try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
            XCTFail("Expected a conflict")
        } catch let error as SSHAgentKeyError {
            XCTAssertEqual(error, .publicKeyFileConflict(publicKeyURL(serverKey).path))
        }
        XCTAssertEqual(try String(contentsOf: publicKeyURL(serverKey), encoding: .utf8), conflicting)
    }

    func testChoosingAgentKeyUpdatesExistingRowsAndAddsMissingOnes() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        var properties = [row, .init(name: "identitiesonly", value: "no")]

        properties.applyIdentityFile(.init(keyName: "My Server", value: "~/a.pub", agentKey: serverKey), to: row.id)

        XCTAssertEqual(properties.map(\.name), ["IdentityFile", "identitiesonly", "IdentityAgent"])
        XCTAssertEqual(properties.map(\.value), ["~/a.pub", "yes", "\"\(OnePasswordAgent.socketPath)\""])
    }

    func testChoosingKeyFileChangesOnlyItsRow() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        var properties = [row, .init(name: "User", value: "deploy")]

        properties.applyIdentityFile(.init(keyName: "id", value: "~/.ssh/id"), to: row.id)

        XCTAssertEqual(properties.map(\.value), ["~/.ssh/id", "deploy"])
    }

    func testKeyMenuShowsOnePasswordSectionOnlyWhenAgentHasKeys() {
        let file = SSHConfigIdentityFileOption(keyName: "id", value: "~/.ssh/id")
        let agent = SSHConfigIdentityFileOption(keyName: "My Server", value: "~/a.pub", agentKey: serverKey)

        let both = SSHConfigIdentityFileMenuPresentation.sections(fileOptions: [file], agentOptions: [agent])
        let filesOnly = SSHConfigIdentityFileMenuPresentation.sections(fileOptions: [file], agentOptions: [])

        XCTAssertEqual(both.map(\.title), [nil, "1Password"])
        XCTAssertEqual(both.last?.items.map(\.title), ["My Server"])
        XCTAssertEqual(filesOnly.map(\.title), [nil])
    }

    func testSavingHostWritesPublicKeyBesideConfig() async throws {
        let model = try makeModel(readOnly: false)
        let value = OnePasswordAgent.identityFileValue(for: serverKey, inDirectory: directory.path)

        try await model.addConfigHost(.init(
            host: "web",
            properties: [.init(name: "IdentityFile", value: value)],
            agentKeys: [serverKey]
        ))

        XCTAssertTrue(fileManager.fileExists(atPath: publicKeyURL(serverKey).path))
        XCTAssertTrue(try String(contentsOf: directory.appending(path: "config"), encoding: .utf8).contains(value))
    }

    func testReadOnlyModeWritesNoPublicKey() async throws {
        let model = try makeModel(readOnly: true)

        do {
            try await model.addConfigHost(.init(host: "web", properties: [], agentKeys: [serverKey]))
            XCTFail("Expected read-only mode to reject the save")
        } catch is ReadOnlyModeRestrictionError {}

        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.path), [])
    }

    private func makeModel(readOnly: Bool) throws -> AppModel {
        let suite = "OnePasswordAgentTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath(directory.path)
        preferences.setReadOnlyModeEnabled(readOnly)
        return AppModel(dependencies: AppModelDependencies(
            keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
            configStorage: SSHConfigStorage(),
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))
    }

    private func publicKeyURL(_ key: SSHAgentKey) -> URL {
        directory.appending(path: "1password/\(key.fileName)")
    }

    private func makeFile(_ name: String, contents: String) throws -> URL {
        let url = directory.appending(path: name)
        try Data(contents.utf8).write(to: url)
        return url
    }

    private func makeScript(_ body: String) throws -> URL {
        let url = try makeFile("ssh-add", contents: "#!/bin/sh\n\(body)\n")
        try fileManager.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: url.path)
        return url
    }
}
