import Darwin
import XCTest
@testable import SSH_Keys_Manager

@MainActor
final class OnePasswordAgentTests: XCTestCase {
    private let fileManager = FileManager.default
    private var directory: URL!

    private let serverKey = SSHAgentKey(name: "My Server", algorithm: "ssh-ed25519", keyData: keyData(1))
    private let otherKey = SSHAgentKey(name: "My Server", algorithm: "ssh-ed25519", keyData: keyData(2))

    private var agentOption: SSHConfigIdentityFileOption {
        .init(keyName: "My Server", value: "~/a.pub", agentKey: serverKey)
    }

    private let fileOption = SSHConfigIdentityFileOption(keyName: "id", value: "~/.ssh/id")
    private let agentValue = "\"\(OnePasswordAgent.socketPath)\""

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
        echo "\(otherKey.publicKeyLine) Zeta - web"
        echo "not a key"
        echo "\(serverKey.publicKeyLine) My Server"
        echo "\(serverKey.publicKeyLine) My Server in another vault"
        """)

        let provider = OnePasswordAgent(socketURL: socket, sshAddURL: sshAdd)
        let model = try makeModel(readOnly: true, agentKeyProvider: provider)
        let sources = await model.loadAgentIdentityFileOptions()
        let source = try XCTUnwrap(sources.first)
        XCTAssertEqual(source.provider, .onePassword)
        XCTAssertEqual(source.status, .ready)
        XCTAssertEqual(source.options.map(\.displayName), ["My Server", "Zeta - web"])
        let first = try XCTUnwrap(source.options.first)
        XCTAssertEqual(first.agentKey, serverKey)
        XCTAssertEqual(first.provider, source.provider)
        XCTAssertEqual(first.fingerprint, serverKey.fingerprint)
        XCTAssertEqual(first.value, OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path))
        XCTAssertFalse(fileManager.fileExists(atPath: publicKeyURL(serverKey).deletingLastPathComponent().path))
    }

    func testAgentDistinguishesUnavailableEmptyAndFailedListings() async throws {
        let socket = try makeFile("agent.sock", contents: "")
        let missing = await OnePasswordAgent(socketURL: directory.appending(path: "none")).loadKeys(inDirectory: directory.path)
        XCTAssertEqual(missing.status, .unavailable)
        let cases: [(String, SSHAgentStatus)] = [
            ("exit 2", .unavailable),
            ("echo 'The agent has no identities.'; exit 1", .ready),
            ("echo \"\(serverKey.publicKeyLine)\"; exit 1", .failed),
            ("echo malformed", .failed)
        ]
        for (body, expected) in cases {
            let provider = OnePasswordAgent(socketURL: socket, sshAddURL: try makeScript(body))
            let source = await provider.loadKeys(inDirectory: directory.path)
            XCTAssertEqual(source.status, expected, body)
            XCTAssertTrue(source.options.isEmpty)
        }
    }

    func testOfflineMetadataOnlyUsesMatchingPublicFilesInThisWorkspace() async throws {
        let provider = OnePasswordAgent(socketURL: directory.appending(path: "absent.sock"))
        _ = try await provider.savePublicKeys([serverKey, otherKey], inDirectory: directory.path)
        let path = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)
        let model = try makeModel(readOnly: true, agentKeyProvider: provider)
        let paths = [path, "/elsewhere/agent-keys/" + otherKey.fileName]
        let sources = await model.loadAgentIdentityFileOptions(savedPaths: paths)
        let source = try XCTUnwrap(sources.first)
        XCTAssertEqual(source.status, .unavailable)
        XCTAssertTrue(source.options.isEmpty)
        XCTAssertEqual(source.savedOptions.map(\.value), [path])
        let metadata = try XCTUnwrap(source.savedOptions.first)
        XCTAssertNil(metadata.agentKey)
        XCTAssertEqual(metadata.fingerprint, serverKey.fingerprint)
        let summary = SSHHostKeySummary(path: path, files: [], sources: sources, selection: nil)
        XCTAssertEqual(summary.subtitle, metadata.detail)
        XCTAssertFalse(summary.title.contains(serverKey.fileName))

        let url = publicKeyURL(serverKey)
        let mismatched = serverKey.publicKeyLine.replacing("ssh-ed25519", with: "ssh-rsa")
        try mismatched.write(to: url, atomically: true, encoding: .utf8)
        let mislabeled = await provider.loadKeys(inDirectory: directory.path, savedPaths: paths)
        XCTAssertTrue(mislabeled.savedOptions.isEmpty)
        try otherKey.publicKeyLine.write(to: url, atomically: true, encoding: .utf8)
        let changed = await provider.loadKeys(inDirectory: directory.path, savedPaths: paths)
        XCTAssertTrue(changed.savedOptions.isEmpty)
        try fileManager.removeItem(at: url)
        let target = try makeFile("outside.pub", contents: serverKey.publicKeyLine)
        try fileManager.createSymbolicLink(at: url, withDestinationURL: target)
        let linked = await provider.loadKeys(inDirectory: directory.path, savedPaths: paths)
        XCTAssertTrue(linked.savedOptions.isEmpty)
    }

    func testAvailableAgentDoesNotHideAChangedOrUnsafePublicFile() async throws {
        let provider = OnePasswordAgent(
            socketURL: try makeFile("agent.sock", contents: ""),
            sshAddURL: try makeScript("echo '\(serverKey.publicKeyLine) Server'\necho '\(otherKey.publicKeyLine) Other'")
        )
        _ = try await provider.savePublicKeys([serverKey, otherKey], inDirectory: directory.path)
        let path = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)
        let otherPath = OnePasswordAgent.identityFilePath(for: otherKey, inDirectory: directory.path)
        let url = publicKeyURL(serverKey)
        let changed = otherKey.publicKeyLine + "\n"
        try changed.write(to: url, atomically: true, encoding: .utf8)

        let source = await provider.loadKeys(inDirectory: directory.path, savedPaths: [path, otherPath])
        XCTAssertEqual(source.status, .ready)
        XCTAssertEqual(source.savedFileIssues, [path: .mismatch])
        XCTAssertEqual(source.savedOptions.map(\.value), [otherPath])
        let healthy = SSHHostKeySummary(path: otherPath, files: [], sources: [source], selection: nil)
        XCTAssertEqual(healthy.title, "Other")
        XCTAssertNil(healthy.statusMessage)
        let listed = try XCTUnwrap(source.options.first { $0.value == path })
        for choice in [nil, listed] {
            let summary = SSHHostKeySummary(path: path, files: [], sources: [source], selection: choice)
            XCTAssertTrue(summary.unavailable)
            XCTAssertNotEqual(summary.title, listed.displayName)
            XCTAssertFalse(summary.subtitle.contains(listed.detail))
            XCTAssertEqual(summary.statusMessage, L10n.text("The public key file does not match the agent key."))
        }
        await assertThrows(SSHAgentKeyError.publicKeyFileConflict(url.path)) {
            _ = try await provider.savePublicKeys([self.serverKey], inDirectory: self.directory.path)
        }
        XCTAssertEqual(try contents(of: serverKey), changed)

        try (serverKey.publicKeyLine + " comment\n" + changed).write(to: url, atomically: true, encoding: .utf8)
        let malformed = await provider.loadKeys(inDirectory: directory.path, savedPaths: [path])
        XCTAssertEqual(malformed.savedFileIssues[path], .unverifiable)
        try fileManager.removeItem(at: url)
        let target = try makeFile("outside.pub", contents: serverKey.publicKeyLine)
        try fileManager.createSymbolicLink(at: url, withDestinationURL: target)
        let linked = await provider.loadKeys(inDirectory: directory.path, savedPaths: [path])
        XCTAssertEqual(linked.savedFileIssues[path], .unverifiable)
        XCTAssertTrue(linked.savedOptions.isEmpty)
    }

    func testMissingPublicFileRequiresExplicitReselectionBeforeRestore() async throws {
        let provider = OnePasswordAgent(
            socketURL: try makeFile("agent.sock", contents: ""),
            sshAddURL: try makeScript("echo '\(serverKey.publicKeyLine) Server'")
        )
        let path = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)
        let source = await provider.loadKeys(inDirectory: directory.path, savedPaths: [path])
        XCTAssertEqual(source.savedFileIssues[path], .missing)
        let listed = try XCTUnwrap(source.options.first)
        let row = SSHConfigHostPropertyValue(name: "IdentityFile", value: listed.configValue)
        var properties = [row, SSHConfigHostPropertyValue(name: "IdentityAgent", value: agentValue)]
        var settings = SSHConfigAgentSettings(properties: properties)
        let saved = SSHHostKeySummary(path: path, files: [], sources: [source], selection: settings.selection(for: row))
        XCTAssertTrue(saved.unavailable)
        XCTAssertEqual(saved.statusMessage, L10n.text("Public key file missing. Select the key again to restore it."))
        XCTAssertTrue(settings.selectedKeys(in: properties).isEmpty)
        XCTAssertFalse(fileManager.fileExists(atPath: publicKeyURL(serverKey).deletingLastPathComponent().path))

        settings.applyChoice(listed, to: row.id, in: &properties)
        let pending = SSHHostKeySummary(path: path, files: [], sources: [source], selection: settings.selection(for: properties[0]))
        XCTAssertNil(pending.statusMessage)
        XCTAssertEqual(pending.title, "Server")
        XCTAssertFalse(fileManager.fileExists(atPath: publicKeyURL(serverKey).path))
        _ = try await provider.savePublicKeys(settings.selectedKeys(in: properties), inDirectory: directory.path)
        XCTAssertEqual(try contents(of: serverKey), serverKey.publicKeyLine + "\n")
        try fileManager.removeItem(at: publicKeyURL(serverKey))
        let removed = await provider.loadKeys(inDirectory: directory.path, savedPaths: [path])
        XCTAssertEqual(removed.savedFileIssues[path], .missing)
    }

    func testPickerShowsAgentStatusOnlyForTheSelectedProviderEvenDuringSearch() {
        let ready = SSHAgentSource(provider: .onePassword, status: .ready, options: [agentOption])
        func groups(_ scope: SSHKeyPickerPopover.Scope, _ query: String, _ source: SSHAgentSource) -> [SSHKeyPickerPopover.KeyGroup] {
            SSHKeyPickerPopover.filteredGroups(files: [fileOption], sources: [source], scope: scope, search: query)
        }
        XCTAssertEqual(groups(.all, "", ready).flatMap(\.options), [fileOption, agentOption])
        XCTAssertEqual(groups(.local, "", ready).flatMap(\.options), [fileOption])
        XCTAssertEqual(groups(.agent(.onePassword), "server", ready).flatMap(\.options), [agentOption])
        XCTAssertTrue(groups(.agent(.onePassword), "unknown", ready).isEmpty)
        for status in [SSHAgentStatus.unavailable, .loading, .failed, .ready] {
            let source = SSHAgentSource(provider: .onePassword, status: status, options: [], savedOptions: [agentOption])
            XCTAssertEqual(groups(.all, "", source).map(\.id), [.local])
            XCTAssertTrue(groups(.all, "unknown", source).isEmpty)
            XCTAssertEqual(groups(.agent(.onePassword), "unknown", source).first?.source?.status, status)
            XCTAssertTrue(groups(.agent(.onePassword), "", source).flatMap(\.options).isEmpty)
            XCTAssertTrue(groups(.local, "unknown", source).isEmpty)
        }
    }

    func testAgentKeysWithoutNamesHaveDistinctFingerprintLabels() throws {
        let options = try [serverKey, otherKey].map { key in
            let parsed = try XCTUnwrap(SSHAgentKey(publicKeyLine: key.publicKeyLine, provider: .onePassword))
            return SSHConfigIdentityFileOption(keyName: parsed.name, value: parsed.fileName, agentKey: parsed)
        }
        XCTAssertTrue(options[0].displayName.hasPrefix("ED25519 · SHA256:"))
        XCTAssertNotEqual(options[0].displayName, options[1].displayName)
        XCTAssertFalse(options[0].displayName.contains(serverKey.fileName))
    }

    func testPublicKeyFilesDoNotRevealTheItemName() {
        let renamed = SSHAgentKey(name: "../../Client X", algorithm: "ssh-ed25519", keyData: serverKey.keyData)

        XCTAssertNotNil(serverKey.fileName.wholeMatch(of: /1password-[0-9a-f]{16}\.pub/))
        XCTAssertNotEqual(serverKey.fileName, otherKey.fileName)
        XCTAssertEqual(renamed.fileName, serverKey.fileName)
        XCTAssertEqual(renamed.publicKeyLine, "ssh-ed25519 \(serverKey.keyData.base64EncodedString())")
    }

    func testIdentityFileValueIsEscapedForTheConfig() {
        for (directory, expected) in [
            ("~/none", "~/none/agent-keys/\(serverKey.fileName)"),
            ("/none/my \"keys\"", "\"/none/my \\\"keys\\\"/agent-keys/\(serverKey.fileName)\"")
        ] {
            let path = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory)
            XCTAssertEqual(SSHConfigIdentityFileOption(keyName: "", value: path).configValue, expected)
        }
    }

    func testSavePublicKeysCanRepeatButNeverReplacesAnotherKey() async throws {
        let agent = OnePasswordAgent()
        _ = try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
        let repeated = try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
        XCTAssertTrue(repeated.files.isEmpty)
        XCTAssertEqual(try contents(of: serverKey), serverKey.publicKeyLine + "\n")

        // The first key of a failed save goes away. Files from before stay.
        let conflicting = otherKey.publicKeyLine + "\n"
        try Data(conflicting.utf8).write(to: publicKeyURL(serverKey))
        await assertThrows(SSHAgentKeyError.publicKeyFileConflict(publicKeyURL(serverKey).path)) {
            _ = try await agent.savePublicKeys([self.otherKey, self.serverKey], inDirectory: self.directory.path)
        }
        XCTAssertEqual(try contents(of: serverKey), conflicting)
        XCTAssertFalse(fileManager.fileExists(atPath: publicKeyURL(otherKey).path))
    }

    func testSavePublicKeysNeverWritesThroughLinks() async throws {
        let agent = OnePasswordAgent()
        let outside = directory.appending(path: "outside")
        let workspace = directory.appending(path: "ssh")
        let folder = workspace.appending(path: "agent-keys")
        for url in [outside, workspace] {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
        }

        try fileManager.createSymbolicLink(at: folder, withDestinationURL: outside)
        await assertThrows(SSHAgentKeyError.unsafePublicKeyFolder(folder.path)) {
            _ = try await agent.savePublicKeys([self.serverKey], inDirectory: workspace.path)
        }
        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: outside.path), [])

        // A link in place of the key file, also one that points nowhere.
        try fileManager.removeItem(at: folder)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: false)
        let link = folder.appending(path: serverKey.fileName)
        try fileManager.createSymbolicLink(at: link, withDestinationURL: outside.appending(path: "new"))
        await assertThrows(SSHAgentKeyError.publicKeyFileConflict(link.path)) {
            _ = try await agent.savePublicKeys([self.serverKey], inDirectory: workspace.path)
        }
        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: outside.path), [])
        XCTAssertNoThrow(try fileManager.destinationOfSymbolicLink(atPath: link.path))
    }

    func testRemovingSavedKeysKeepsFilesThatChangedSince() async throws {
        let agent = OnePasswordAgent()
        let saved = try await agent.savePublicKeys([serverKey, otherKey], inDirectory: directory.path)
        try Data("mine".utf8).write(to: publicKeyURL(otherKey), options: .atomic)

        await agent.removePublicKeys(saved)

        XCTAssertFalse(fileManager.fileExists(atPath: publicKeyURL(serverKey).path))
        XCTAssertEqual(try contents(of: otherKey), "mine")
    }

    func testRollbackKeepsInPlaceChangesEvenWhenFileSizeIsUnchanged() async throws {
        let agent = OnePasswordAgent()
        let saved = try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
        let edited = otherKey.publicKeyLine + "\n"
        let handle = try FileHandle(forWritingTo: publicKeyURL(serverKey))
        try handle.write(contentsOf: Data(edited.utf8))
        try handle.close()

        await agent.removePublicKeys(saved)

        XCTAssertEqual(try contents(of: serverKey), edited)
    }

    func testRollbackKeepsReplacementFolderEvenWhenEmpty() async throws {
        let agent = OnePasswordAgent()
        let saved = try await agent.savePublicKeys([serverKey], inDirectory: directory.path)
        let folder = directory.appending(path: "agent-keys")
        try fileManager.moveItem(at: folder, to: directory.appending(path: "moved"))
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: false)

        await agent.removePublicKeys(saved)

        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: folder.path), [])
    }

    func testRollbackRechecksMovedEntryAndNeverOverwritesANewerFile() throws {
        let folder = Darwin.open(directory.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard folder >= 0 else { return XCTFail("Could not open test directory") }
        defer { Darwin.close(folder) }

        for reuseName in [false, true] {
            let name = reuseName ? "reused.pub" : "restored.pub"
            let url = try makeFile(name, contents: "original")
            var movedURL: URL?
            OnePasswordAgent.removeIfUnchanged(named: name, in: folder) { candidate in
                do {
                    if candidate == name {
                        // Simulate a replacement just after the initial check.
                        try Data("changed".utf8).write(to: url, options: .atomic)
                        return true
                    }
                    movedURL = directory.appending(path: candidate)
                    if reuseName {
                        try Data("new".utf8).write(to: url, options: .withoutOverwriting)
                    }
                } catch {
                    XCTFail("Could not simulate concurrent edit: \(error)")
                }
                return false
            }

            let moved = try XCTUnwrap(movedURL)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), reuseName ? "new" : "changed")
            if reuseName {
                XCTAssertEqual(try String(contentsOf: moved, encoding: .utf8), "changed")
            } else {
                XCTAssertFalse(fileManager.fileExists(atPath: moved.path))
            }
        }
    }

    func testChoosingAgentKeyAddsOnlyMissingSettings() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        let cases: [(before: [SSHConfigHostPropertyValue], after: [String])] = [
            ([], [agentValue, "yes"]),
            ([.init(name: "identitiesonly", value: "no")], ["no", agentValue]),
            ([.init(name: "IdentityAgent"), .init(name: "IdentitiesOnly")], [agentValue, "yes"]),
            ([.init(name: "IdentityAgent", value: agentValue + " # work")], [agentValue + " # work", "yes"]),
            ([.init(name: "PKCS11Provider", value: "none # disabled")], ["none # disabled", agentValue, "yes"]),
            ([.init(name: "PKCS11Provider", value: "/lib/card.so")], ["/lib/card.so", agentValue])
        ]

        for (before, after) in cases {
            var properties = [row] + before
            var settings = SSHConfigAgentSettings(properties: properties)
            XCTAssertFalse(settings.needsConfirmation(toChoose: agentOption, for: row.id, in: properties, sources: []))
            settings.choose(agentOption, for: row.id, in: &properties)
            XCTAssertEqual(properties.map(\.value), ["~/a.pub"] + after)

            settings.choose(fileOption, for: row.id, in: &properties)
            XCTAssertEqual(properties.map(\.name), ["IdentityFile"] + before.map(\.name))
            XCTAssertEqual(properties.map(\.value), ["~/.ssh/id"] + before.map(\.value))
        }
    }

    func testAddingProviderAfterKeySelectionOnlyRevertsAutomaticIdentitiesOnly() throws {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        let provider = SSHConfigHostPropertyValue(name: "PKCS11Provider", value: "\"/lib/work card.so\" # work")
        var properties = [row]
        var settings = SSHConfigAgentSettings(properties: properties)
        settings.choose(agentOption, for: row.id, in: &properties)
        properties.append(provider)

        XCTAssertEqual(settings.resolved(properties).map(\.value), [agentOption.value, agentValue, provider.value])
        let index = try XCTUnwrap(properties.firstIndex { $0.name == "IdentitiesOnly" })
        properties[index].value = "yes # keep"
        XCTAssertEqual(settings.resolved(properties), properties)
    }

    func testSwitchingAgentsPreservesInlineCommentAndRestoresOriginalValue() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        let original = SSHConfigHostPropertyValue(name: "IdentityAgent", value: "\"~/work #1.sock\"  # production")
        var properties = [row, original]
        var settings = SSHConfigAgentSettings(properties: properties)
        settings.choose(agentOption, for: row.id, in: &properties)
        XCTAssertEqual(settings.resolved(properties)[1].value, agentValue + "  # production")

        settings.choose(fileOption, for: row.id, in: &properties)
        XCTAssertEqual(properties[1], original)
    }

    func testReselectingAndSwitchingIdentityFilesPreservesInlineComment() {
        let comment = "\t# production"
        let row = SSHConfigHostPropertyValue(name: "IdentityFile", value: "\"~/work #1.pub\"" + comment)
        var properties = [row]
        var settings = SSHConfigAgentSettings(properties: properties)

        for option in [agentOption, agentOption, fileOption] {
            settings.choose(option, for: row.id, in: &properties)
            XCTAssertEqual(settings.resolved(properties).first?.value, option.configValue + comment)
        }
    }

    func testReplacingAnotherAgentNeedsConfirmation() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        let customAgent = SSHConfigHostPropertyValue(name: "IdentityAgent", value: "~/work.sock")
        let hardwareKey = SSHConfigHostPropertyValue(name: "IdentityFile", value: "~/.ssh/token.pub")
        let otherAgentKey = SSHConfigHostPropertyValue(name: "IdentityFile", value: "\"~/b.pub\"")
        let options = [agentOption, .init(keyName: "B", value: "~/b.pub", agentKey: otherKey)]
        let source = SSHAgentSource(provider: .onePassword, status: .ready, options: options)

        for (properties, option, expected) in [
            ([row, customAgent], agentOption, true),
            ([row, customAgent], fileOption, false),
            ([row, hardwareKey], agentOption, true),
            ([row, otherAgentKey], agentOption, true),
            ([row, .init(name: "IdentityFile", value: "~/.ssh/id")], agentOption, false)
        ] {
            XCTAssertEqual(
                SSHConfigAgentSettings(properties: properties)
                    .needsConfirmation(toChoose: option, for: row.id, in: properties, sources: [source]),
                expected
            )
        }

        // Once confirmed, removing the row brings the user's agent back.
        var properties = [row, customAgent]
        var settings = SSHConfigAgentSettings(properties: properties)
        settings.choose(agentOption, for: row.id, in: &properties)
        XCTAssertEqual(properties[1].value, agentValue)
        properties.removeFirst()
        settings.undoUnusedEdits(in: &properties)
        XCTAssertEqual(properties, [customAgent])
    }

    func testAddingSecondAgentKeyRequiresVerifiedOrExplicitFirstKey() {
        let first = SSHConfigHostPropertyValue(name: "IdentityFile", value: agentOption.configValue)
        let second = SSHConfigIdentityFileOption(keyName: "B", value: "~/b.pub", agentKey: otherKey)
        var properties = [first]
        var settings = SSHConfigAgentSettings(properties: properties)
        var source = SSHAgentSource(provider: .onePassword, status: .ready, options: [agentOption, second])
        func needsConfirmation() -> Bool {
            settings.needsConfirmation(toChoose: second, for: UUID(), in: properties, sources: [source])
        }

        XCTAssertTrue(needsConfirmation())
        source.savedOptions = [.init(keyName: "", value: agentOption.value, fingerprint: serverKey.fingerprint)]
        XCTAssertFalse(needsConfirmation())
        for issue in [SSHAgentSource.SavedFileIssue.mismatch, .missing, .unverifiable] {
            source.savedFileIssues[agentOption.value] = issue
            XCTAssertTrue(needsConfirmation())
        }
        source.savedFileIssues = [:]
        source.savedOptions = [.init(keyName: "", value: agentOption.value, fingerprint: otherKey.fingerprint)]
        XCTAssertTrue(needsConfirmation())
        source = SSHAgentSource(provider: .onePassword, status: .ready, options: [second], savedOptions: [agentOption])
        XCTAssertTrue(needsConfirmation())

        settings.choose(agentOption, for: first.id, in: &properties)
        properties.removeAll { $0.name == "IdentityAgent" }
        source.savedOptions = []
        XCTAssertFalse(needsConfirmation())
    }

    func testSettingsStayWhileAnotherAgentKeyIsUsedOrAfterManualChanges() {
        let first = SSHConfigHostPropertyValue(name: "IdentityFile")
        let second = SSHConfigHostPropertyValue(name: "IdentityFile")
        var properties = [first, second]
        var settings = SSHConfigAgentSettings(properties: properties)
        let otherOption = SSHConfigIdentityFileOption(keyName: "B", value: "~/b.pub", agentKey: otherKey)
        settings.choose(agentOption, for: first.id, in: &properties)
        settings.choose(otherOption, for: second.id, in: &properties)

        settings.choose(fileOption, for: first.id, in: &properties)
        XCTAssertEqual(properties.map(\.value), ["~/.ssh/id", "~/b.pub", agentValue, "yes"])

        properties[2].value = "~/mine.sock"
        settings.choose(fileOption, for: second.id, in: &properties)
        XCTAssertEqual(properties.map(\.value), ["~/.ssh/id", "~/.ssh/id", "~/mine.sock"])
    }

    func testUndoKeepsAnAgentTypedBetweenTwoChoices() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        var properties = [row]
        var settings = SSHConfigAgentSettings(properties: properties)
        settings.choose(agentOption, for: row.id, in: &properties)
        properties[1].value = "~/mine.sock"
        settings.choose(agentOption, for: row.id, in: &properties)
        XCTAssertEqual(properties[1].value, agentValue)

        settings.choose(fileOption, for: row.id, in: &properties)

        XCTAssertEqual(properties.map(\.value), ["~/.ssh/id", "~/mine.sock"])
    }

    func testTypingOverChosenKeyRestoresTheUserSettingsOnSave() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        let customAgent = SSHConfigHostPropertyValue(name: "IdentityAgent", value: "~/work.sock")
        var properties = [row, customAgent]
        var settings = SSHConfigAgentSettings(properties: properties)
        settings.choose(agentOption, for: row.id, in: &properties)
        XCTAssertEqual(settings.resolved(properties), properties)

        for typed in ["~/.ssh/id", "", "~/work-key.pub", "\"~/work key.pub\" # work"] {
            properties[0].value = typed
            XCTAssertEqual(settings.resolved(properties), [properties[0], customAgent])
            XCTAssertTrue(settings.selectedKeys(in: properties).isEmpty)
            XCTAssertFalse(settings.leavesUnusedAgent(in: properties))
        }
    }

    func testOnlyExplicitSelectionsStillInTheirRowsSavePublicKeys() {
        let saved = SSHConfigHostPropertyValue(name: "IdentityFile", value: agentOption.value)
        let agent = SSHConfigHostPropertyValue(name: "IdentityAgent", value: agentValue)
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        var properties = [saved, agent, row]
        var settings = SSHConfigAgentSettings(properties: properties)
        XCTAssertTrue(settings.selectedKeys(in: properties).isEmpty)

        settings.choose(agentOption, for: row.id, in: &properties)
        properties[2].value = "\"~/a.pub\" # selected"
        XCTAssertEqual(settings.selectedKeys(in: properties), [serverKey])
        properties.remove(at: 2)
        XCTAssertTrue(settings.selectedKeys(in: properties).isEmpty)
        XCTAssertEqual(settings.resolved(properties), [saved, agent])

        properties[0].value = "~/work-key.pub"
        XCTAssertTrue(settings.leavesUnusedAgent(in: properties))
        XCTAssertEqual(settings.resolved(properties), [properties[0], agent])
    }

    func testLinkToTheOnePasswordSocketIsTheSameAgent() throws {
        let socket = try makeFile("agent.sock", contents: "")
        let link = directory.appending(path: "short.sock")
        try fileManager.createSymbolicLink(at: link, withDestinationURL: socket)

        XCTAssertTrue(OnePasswordAgent.isSocketValue("\"\(link.path)\" # short", socketPath: socket.path))
        XCTAssertFalse(OnePasswordAgent.isSocketValue("SSH_AUTH_SOCK", socketPath: socket.path))
        for token in ["%d", "${HOME}"] {
            let value = agentValue.replacing("~/", with: token + "/")
            XCTAssertTrue(OnePasswordAgent.isSocketValue(value))
            XCTAssertFalse(OnePasswordAgent.isSocketValue(value, forForwarding: true))
        }
    }

    func testLeavingAgentKeyOfSavedHostKeepsItsSettingsAndSaysSo() {
        let row = SSHConfigHostPropertyValue(name: "IdentityFile", value: "~/a.pub")
        var properties = [
            row,
            .init(name: "IdentityAgent", value: agentValue),
            .init(name: "IdentitiesOnly", value: "yes")
        ]
        let saved = properties
        var settings = SSHConfigAgentSettings(properties: properties)
        XCTAssertFalse(settings.leavesUnusedAgent(in: properties))

        settings.choose(fileOption, for: row.id, in: &properties)

        XCTAssertEqual(Array(properties.dropFirst()), Array(saved.dropFirst()))
        XCTAssertTrue(settings.leavesUnusedAgent(in: properties))
        // A host that uses 1Password without a key file never sees the hint.
        XCTAssertFalse(SSHConfigAgentSettings(properties: [saved[1]]).leavesUnusedAgent(in: [saved[1]]))
    }

    func testKeySummaryKeepsAgentIdentityOnRefreshWithoutSavingAnExistingKey() {
        let path = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)
        let option = SSHConfigIdentityFileOption(keyName: serverKey.name, value: path, agentKey: serverKey)
        let row = SSHConfigHostPropertyValue(name: "IdentityFile", value: option.configValue + " # saved")
        let settings = SSHConfigAgentSettings(properties: [row])
        var source = SSHAgentSource(provider: .onePassword, status: .ready, options: [option])
        let typed = SSHHostKeySummary(path: path, files: [], sources: [source], selection: nil)
        XCTAssertEqual(typed.statusMessage, L10n.text("Unable to verify the public key file."))
        source.savedOptions = [.init(keyName: "", value: path, algorithm: serverKey.algorithm, fingerprint: serverKey.fingerprint)]
        let saved = SSHHostKeySummary(path: path, files: [], sources: [source], selection: settings.selection(for: row))
        XCTAssertEqual(saved.title, serverKey.name)
        XCTAssertTrue(saved.subtitle.contains("1Password"))
        XCTAssertFalse(saved.unavailable)
        XCTAssertTrue(settings.selectedKeys(in: [row]).isEmpty)

        let offline = SSHHostKeySummary(path: path, files: [], sources: [], selection: nil)
        XCTAssertTrue(offline.unavailable)
        XCTAssertTrue(offline.title.contains("1Password"))
        XCTAssertEqual(offline.statusMessage, L10n.text("SSH agent unavailable"))
        for (status, message) in [(SSHAgentStatus.loading, L10n.text("Loading SSH keys…")),
                                  (.failed, L10n.text("Unable to load SSH keys")),
                                  (.ready, L10n.text("Key not found"))] {
            let source = SSHAgentSource(provider: .onePassword, status: status, options: [])
            let summary = SSHHostKeySummary(path: path, files: [], sources: [source], selection: nil)
            XCTAssertEqual(summary.statusMessage, message)
            XCTAssertEqual(summary.unavailable, status != .loading)
        }
        let retry = SSHHostKeySummary(path: path, files: [], sources: [], selection: option)
        XCTAssertEqual(retry.title, serverKey.name)
        XCTAssertTrue(retry.unavailable)
    }

    func testKeyDetailsKeepExistingDirectivesInOrderWhenReopeningMultipleKeys() {
        let explicit = SSHConfigHostPropertyValue(name: "IdentitiesOnly", value: "no # keep")
        var rows = [SSHConfigHostPropertyValue(name: "Port", value: "22"), explicit]
        var settings = SSHConfigAgentSettings(properties: rows)
        settings.applyChoice(agentOption, to: UUID(), in: &rows)
        settings.applyChoice(fileOption, to: UUID(), in: &rows)
        let saved = settings.resolved(rows)
        let reopened = SSHConfigAgentSettings(properties: saved)
        let details = saved.filter { reopened.isKeyDetail($0, in: saved) }
        XCTAssertEqual(details, rows.filter { settings.isKeyDetail($0, in: rows) })
        XCTAssertEqual(details.map(\.name), ["IdentitiesOnly", "IdentityFile", "IdentityAgent", "IdentityFile"])
        XCTAssertEqual(details.first, explicit)
        XCTAssertFalse(reopened.isKeyDetail(explicit, in: [explicit]))
    }

    func testUnfinishedIdentityFileStaysEditableOutsideThePicker() {
        let disabled = SSHConfigHostPropertyValue(name: "IdentityFile", value: "none # disabled")
        XCTAssertNil(disabled.identityFilePath)
        XCTAssertFalse(SSHConfigAgentSettings(properties: [disabled]).isKeyDetail(disabled, in: [disabled]))
        XCTAssertEqual(SSHConfigHostPropertyValue(name: "IdentityFile", value: "~/none").identityFilePath, "~/none")
        let unfinished = SSHConfigHostPropertyValue(name: "IdentityFile", value: "\"~/Team Keys")
        let settings = SSHConfigAgentSettings(properties: [unfinished])
        XCTAssertFalse(settings.isKeyDetail(unfinished, in: [unfinished]))
        var completed = unfinished
        completed.value += "\""
        XCTAssertTrue(settings.isKeyDetail(completed, in: [completed]))
    }

    func testLiteralFileWithPercentDoesNotBecomeAHostTemplate() throws {
        let option = SSHConfigIdentityFileOption(keyName: "id_%h", value: "~/Team Keys/id_%h")
        let row = SSHConfigHostPropertyValue(name: "IdentityFile", value: option.configValue)
        XCTAssertEqual(row.value, "\"~/Team Keys/id_%%h\"")
        XCTAssertEqual(row.identityFilePath, option.value)
        let template = SSHConfigHostPropertyValue(name: "IdentityFile", value: "\"~/Team Keys/id_%h\"")
        XCTAssertFalse(SSHConfigAgentSettings(properties: [template]).isKeyDetail(template, in: [template]))

        let config = try makeFile("config", contents: "Host demo\n    IdentityFile \(row.value)\n    IdentityFile \(template.value)\n")
        var document = try SSHConfigDocument.load(fromDirectory: directory.path)
        XCTAssertTrue(document.renameIdentityFileReferences([option.value: "~/new%name"]))
        try document.write(propertyIndentation: .default, backupLimit: 0)
        let saved = try String(contentsOf: config, encoding: .utf8)
        XCTAssertTrue(saved.contains("IdentityFile \"~/new%%name\""))
        XCTAssertTrue(saved.contains("IdentityFile \(template.value)"))
    }

    func testAddingAndChangingKeysPreservesManualFieldsAndOrder() {
        let original = SSHConfigHostPropertyValue(name: "IdentityFile", value: "~/other # keep")
        let explicit = SSHConfigHostPropertyValue(name: "IdentitiesOnly", value: "no")
        var rows = [original, explicit]
        var settings = SSHConfigAgentSettings(properties: rows)
        let id = UUID()
        settings.applyChoice(agentOption, to: id, in: &rows)
        XCTAssertTrue(rows.allSatisfy { settings.isKeyDetail($0, in: rows) })
        XCTAssertEqual(settings.selectedKeys(in: rows), [serverKey])
        settings.applyChoice(fileOption, to: id, in: &rows)
        XCTAssertEqual(rows, [original, explicit, .init(id: id, name: "IdentityFile", value: fileOption.configValue)])
        XCTAssertTrue(settings.selectedKeys(in: rows).isEmpty)
    }

    func testPickerDistinguishesEqualAgentNamesWithFingerprints() {
        let options = [serverKey, otherKey].map {
            SSHConfigIdentityFileOption(keyName: $0.name, value: $0.fileName, agentKey: $0)
        }
        XCTAssertEqual(options[0].displayName, options[1].displayName)
        XCTAssertNotEqual(options[0].detail, options[1].detail)
    }

    func testSavingHostWritesPublicKeyBesideConfig() async throws {
        let model = try makeModel(readOnly: false)
        let value = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)

        try await model.addConfigHost(.init(
            host: "web",
            properties: [.init(name: "IdentityFile", value: value)],
            agentKeys: [serverKey]
        ))

        XCTAssertTrue(fileManager.fileExists(atPath: publicKeyURL(serverKey).path))
        XCTAssertTrue(try String(contentsOf: directory.appending(path: "config"), encoding: .utf8).contains(value))
    }

    func testMovingPortAcrossHiddenIdentityPreservesKeyOrder() {
        let template = SSHConfigHostPropertyValue(name: "IdentityFile", value: "~/.ssh/%h")
        let hidden = SSHConfigHostPropertyValue(name: "IdentityFile", value: "~/.ssh/work")
        let port = SSHConfigHostPropertyValue(name: "Port", value: "22")

        var rows = [template, hidden, port]
        rows.moveProperty(from: 2, to: 0)
        XCTAssertEqual(rows, [port, template, hidden])

        rows = [port, hidden, template]
        rows.moveProperty(from: 0, to: 2)
        XCTAssertEqual(rows, [hidden, template, port])
    }

    func testAbsoluteHomeIdentitiesMatchPickerPathsWithoutRewritingTheConfig() throws {
        let folder = NSHomeDirectory() + "/Test Keys"
        let local = folder + "/work"
        let agent = folder + "/agent-keys/" + serverKey.fileName
        let arguments = [local, agent].map { SSHConfigDirective.identityFileArgument($0) + " # keep" }
        let rows = arguments.map { SSHConfigHostPropertyValue(name: "IdentityFile", value: $0) }
        let file = SSHConfigIdentityFileOption(keyName: "work", value: SSHWorkspacePath.identityPath(local))
        let listed = SSHConfigIdentityFileOption(
            keyName: serverKey.name, value: "~/Test Keys/agent-keys/" + serverKey.fileName, agentKey: serverKey
        )
        let source = SSHAgentSource(
            provider: serverKey.provider, status: .ready, options: [listed], savedFileIssues: [listed.value: .mismatch]
        )
        let used = rows.identityFilePaths(excluding: UUID())
        XCTAssertEqual(used, ["~/Test Keys/work", listed.value])
        for option in [file, listed] {
            XCTAssertNotNil(SSHConfigHostEditorView.keySelectionError(for: option, usedPaths: used, sources: [source]))
        }
        let path = try XCTUnwrap(rows[1].identityFilePath)
        let summary = SSHHostKeySummary(path: path, files: [file], sources: [source], selection: nil)
        XCTAssertEqual(summary.statusMessage, L10n.text("The public key file does not match the agent key."))

        let rendered = try SSHConfigWriter.renderedEntry(for: .init(host: "work", properties: rows))
        for argument in arguments {
            XCTAssertTrue(rendered.contains("IdentityFile " + argument + "\n"))
        }
    }

    func testFilePickerCannotSilentlyTreatAnAgentFileAsALocalKey() {
        let path = OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)
        let listed = SSHConfigIdentityFileOption(keyName: serverKey.name, value: path, agentKey: serverKey)
        let file = SSHConfigIdentityFileOption(keyName: serverKey.fileName, value: path)
        let source = SSHAgentSource(provider: serverKey.provider, status: .ready, options: [listed])
        func error(
            for option: SSHConfigIdentityFileOption,
            used: Set<String> = [],
            sources: [SSHAgentSource] = []
        ) -> LocalizedStringResource? {
            SSHConfigHostEditorView.keySelectionError(for: option, usedPaths: used, sources: sources)
        }

        XCTAssertNotNil(error(for: file, sources: [source]))
        XCTAssertNotNil(error(for: file))
        XCTAssertNil(error(for: listed, sources: [source]))
        XCTAssertNotNil(error(for: listed, used: [path], sources: [source]))
        XCTAssertNotNil(error(for: fileOption, used: [fileOption.value]))
        XCTAssertNil(error(for: fileOption))
        for invalidPath in ["~/bad\nkey", "${HOME}/key"] {
            XCTAssertNotNil(error(for: .init(keyName: "Invalid", value: invalidPath)))
        }
    }

    func testMixedKeysSurviveSaveAndRemovingOneKeepsTheOtherAgentKey() async throws {
        let model = try makeModel(readOnly: false)
        let agentOptions = [serverKey, otherKey].map { key in
            SSHConfigIdentityFileOption(
                keyName: key.name,
                value: OnePasswordAgent.identityFilePath(for: key, inDirectory: directory.path),
                agentKey: key
            )
        }
        let local = SSHConfigIdentityFileOption(keyName: "Local key", value: directory.appending(path: "Local key").path)
        var rows: [SSHConfigHostPropertyValue] = []
        var settings = SSHConfigAgentSettings(properties: rows)
        for option in [agentOptions[0], local, agentOptions[1]] {
            settings.applyChoice(option, to: UUID(), in: &rows)
        }
        try await model.addConfigHost(.init(
            host: "mixed", properties: settings.resolved(rows), agentKeys: settings.selectedKeys(in: rows)
        ))

        let entry = try XCTUnwrap(model.configEntries.first)
        let saved = entry.editableProperties
        let paths = [agentOptions[0].value, local.value, agentOptions[1].value]
        XCTAssertEqual(saved.compactMap(\.identityFilePath), paths)
        XCTAssertEqual(saved.identityFilePaths(excluding: UUID()), Set(paths))
        XCTAssertEqual(try contents(of: serverKey), serverKey.publicKeyLine + "\n")
        XCTAssertEqual(try contents(of: otherKey), otherKey.publicKeyLine + "\n")

        let first = try XCTUnwrap(saved.first { $0.identityFilePath == paths[0] })
        XCTAssertEqual(saved.identityFilePaths(excluding: first.id), Set(paths.dropFirst()))
        try await model.updateConfigHost(entry, with: .init(host: entry.host, properties: saved.filter { $0.id != first.id }))
        let updated = try XCTUnwrap(model.configEntries.first).editableProperties
        XCTAssertEqual(updated.compactMap(\.identityFilePath), Array(paths.dropFirst()))
        XCTAssertEqual(updated.filter { $0.name == "IdentityAgent" }.map(\.value), [agentValue])
        XCTAssertEqual(updated.filter { $0.name == "IdentitiesOnly" }.map(\.value), ["yes"])
    }

    func testReadOnlyModeWritesNoPublicKey() async throws {
        let model = try makeModel(readOnly: true)

        do {
            try await model.addConfigHost(.init(host: "web", properties: [], agentKeys: [serverKey]))
            XCTFail("Expected read-only mode to reject the save")
        } catch is ReadOnlyModeRestrictionError {}

        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.path), [])
    }

    func testReadOnlyModeTurnedOnDuringSaveLeavesEverythingUnchanged() async throws {
        let config = try makeFile("config", contents: "Host old\n    User me\n")
        let provider = PausingAgent()
        let model = try makeModel(readOnly: false, agentKeyProvider: provider)
        await model.loadConfigIfNeeded()
        let entry = try XCTUnwrap(model.configEntries.first)
        provider.afterSave = { model.isReadOnlyModeEnabled = true }

        await assertThrows(ReadOnlyModeRestrictionError.unavailable) {
            try await model.updateConfigHost(entry, with: .init(
                host: "old", properties: [.init(name: "User", value: "new")], agentKeys: [self.serverKey]
            ))
        }

        XCTAssertEqual(try String(contentsOf: config, encoding: .utf8), "Host old\n    User me\n")
        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.path), ["config"])
        XCTAssertNil(model.configErrorMessage)
    }

    func testFailedConfigSaveRemovesOnlyNewPublicKeys() async throws {
        let config = try makeFile("config", contents: "Host old\n    User me\n")
        let model = try makeModel(readOnly: false)
        await model.loadConfigIfNeeded()
        let entry = try XCTUnwrap(model.configEntries.first)
        _ = try await OnePasswordAgent().savePublicKeys([otherKey], inDirectory: directory.path)
        try Data("Host changed\n".utf8).write(to: config)

        await assertThrows(SSHConfigWriterError.hostBlockNotFound) {
            try await model.updateConfigHost(entry, with: .init(
                host: "old", properties: [], agentKeys: [self.serverKey, self.otherKey]
            ))
        }

        XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.appending(path: "agent-keys").path), [otherKey.fileName])
    }

    func testSavedPublicKeyWorksWithSubfolderScanRenameAndDelete() async throws {
        // A linked SSH directory, like a dotfiles setup.
        let workspace = directory.appending(path: "dotfiles")
        let link = directory.appending(path: "link")
        try fileManager.createDirectory(at: workspace, withIntermediateDirectories: false)
        try fileManager.createSymbolicLink(at: link, withDestinationURL: workspace)
        let model = try makeModel(readOnly: false, sshDirectory: link, includeSubfolders: true)
        let option = SSHConfigIdentityFileOption(
            keyName: "My Server",
            value: OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: link.path),
            agentKey: serverKey
        )
        let request = SSHConfigHostSaveRequest(
            host: "web",
            properties: [.init(name: "IdentityFile", value: option.configValue)],
            agentKeys: [serverKey]
        )
        await model.loadKeysIfNeeded()
        try await model.addConfigHost(request)

        let key = try XCTUnwrap(model.otherKeys.first)
        XCTAssertEqual(model.selectedKeyID, key.id)
        XCTAssertEqual(key.displayName, "agent-keys/\(serverKey.fileName)")
        XCTAssertEqual(key.fingerprint, serverKey.fingerprint)

        try await model.renameKey(key, to: "web server")
        let renamed = try XCTUnwrap(model.otherKeys.first)
        let config = try String(contentsOf: workspace.appending(path: "config"), encoding: .utf8)
        XCTAssertTrue(config.contains("agent-keys/web server.pub\""), config)

        try await model.deleteKey(renamed)
        XCTAssertTrue(model.otherKeys.isEmpty)
        // Saving the host with the key again brings its file back.
        try await model.updateConfigHost(try XCTUnwrap(model.configEntries.first), with: request)
        XCTAssertTrue(fileManager.fileExists(atPath: workspace.appending(path: "agent-keys/\(serverKey.fileName)").path))
    }

    func testAgentWarningsRespectHostPatternsAndFirstValuesPerAlias() {
        let entries = SSHConfigParser.parseDocument("""
        Host "web-?" backup !web-2 # production
            IdentityAgent none
        Host *
            IdentityAgent \(agentValue) # same socket
            ForwardAgent YES
        Host *
            IdentityAgent ~/ignored.sock
            ForwardAgent no
        """, configPath: directory.appending(path: "config").path).entries
        let properties = [SSHConfigHostPropertyValue(name: "IdentityAgent", value: agentValue)]

        let conflict = SSHConfigAgentPolicy(host: "web-1", properties: properties, entries: entries).warnings
        XCTAssertTrue(conflict.shadowsAgent)
        XCTAssertFalse(conflict.forwardsAgent)

        let excluded = SSHConfigAgentPolicy(host: "web-2 # backup", properties: properties, entries: entries).warnings
        XCTAssertFalse(excluded.shadowsAgent)
        XCTAssertTrue(excluded.forwardsAgent)

        // Deleting a redundant local IdentityAgent still forwards the inherited socket.
        let inherited = SSHConfigAgentPolicy(host: "web-2", properties: [], entries: entries).warnings
        XCTAssertEqual(inherited, .init(forwardsAgent: true))

        let aliases = SSHConfigAgentPolicy(host: "backup web-2", properties: properties, entries: entries).warnings
        XCTAssertTrue(aliases.shadowsAgent)
        XCTAssertTrue(aliases.forwardsAgent)
    }

    func testAgentWarningsReplaceEditedBlockAndInheritForwardingInFileOrder() throws {
        let entries = SSHConfigParser.parseDocument("""
        Host demo
            IdentityAgent none
            ForwardAgent no
        Host *
            IdentityAgent ~/other.sock
            ForwardAgent "yes" # inherited
        """, configPath: directory.appending(path: "config").path).entries
        let editingLine = try XCTUnwrap(entries.first?.lineNumber)
        let agent = SSHConfigHostPropertyValue(name: "IdentityAgent", value: agentValue)
        let inherited = SSHConfigAgentPolicy(host: "demo", properties: [agent], entries: entries, editingLine: editingLine).warnings
        XCTAssertFalse(inherited.shadowsAgent)
        XCTAssertTrue(inherited.forwardsAgent)

        let disabled = SSHConfigAgentPolicy(
            host: "demo", properties: [agent, .init(name: "ForwardAgent", value: "no")],
            entries: entries, editingLine: editingLine
        ).warnings
        XCTAssertFalse(disabled.forwardsAgent)
        let local = SSHConfigAgentPolicy(
            host: "demo", properties: [agent, .init(name: "forwardagent", value: "  yes # local")], entries: []
        ).warnings
        XCTAssertTrue(local.forwardsAgent)
        let manual = SSHConfigAgentPolicy(
            host: "demo", properties: [.init(name: "IdentityAgent", value: "~/manual.sock")], entries: entries
        ).warnings
        XCTAssertFalse(manual.shadowsAgent)
        XCTAssertFalse(manual.forwardsAgent)
    }

    func testWildcardSelectionChecksSpecificHostsAndExplicitForwardingSocket() {
        let entries = SSHConfigParser.parseDocument("""
        Host web-prod
            ForwardAgent yes
        Host web-ci
            IdentityAgent none
            ForwardAgent \(agentValue) # explicit socket
        """, configPath: directory.appending(path: "config").path).entries
        let agent = SSHConfigHostPropertyValue(name: "IdentityAgent", value: agentValue)
        func warnings(_ host: String) -> SSHConfigAgentWarnings {
            SSHConfigAgentPolicy(host: host, properties: [agent], entries: entries).warnings
        }
        XCTAssertEqual(warnings("web-* !web-ci"), .init(forwardsAgent: true))
        XCTAssertEqual(warnings("web-ci"), .init(shadowsAgent: true, forwardsAgent: true))
        XCTAssertEqual(warnings("web-* !web-ci !web-prod"), .init())
    }

    func testInheritedProviderOnlySuppressesAutomaticIdentitiesOnly() async throws {
        let config = try makeFile("config", contents: """
        Host dev
            PKCS11Provider none
        Host *
            PKCS11Provider "/lib/work card.so" # inherited

        """)
        let row = SSHConfigHostPropertyValue(name: "IdentityFile")
        var properties = [row]
        var settings = SSHConfigAgentSettings(properties: properties)
        settings.choose(agentOption, for: row.id, in: &properties)
        func request(_ host: String) -> SSHConfigHostSaveRequest {
            SSHConfigHostSaveRequest(
                host: host, properties: properties, agentKeys: settings.selectedKeys(in: properties),
                automaticIdentitiesOnlyID: settings.automaticIdentitiesOnlyID(in: properties)
            )
        }
        let model = try makeModel(readOnly: false)
        let preview = await model.configStorage.previewIdentitiesOnly(request("prod"), inDirectory: directory.path, editingLine: nil)
        XCTAssertNil(preview)
        let exception = await model.configStorage.previewIdentitiesOnly(request("dev"), inDirectory: directory.path, editingLine: nil)
        XCTAssertEqual(exception, try XCTUnwrap(request("dev").automaticIdentitiesOnlyID))
        try await model.addConfigHost(request("prod"))
        var content = try String(contentsOf: config, encoding: .utf8)
        XCTAssertFalse(content.contains("IdentitiesOnly"))
        XCTAssertTrue(content.contains("IdentityAgent"))
        let document = try SSHConfigDocument.load(fromDirectory: directory.path)
        XCTAssertFalse(SSHConfigAgentPolicy(host: "dev", properties: properties, entries: document.agentContext).usesPKCS11Provider)

        let index = try XCTUnwrap(properties.firstIndex { $0.name == "IdentitiesOnly" })
        properties[index].value = "yes # intentional"
        try await model.addConfigHost(request("manual"))
        content = try String(contentsOf: config, encoding: .utf8)
        XCTAssertTrue(content.contains("IdentitiesOnly yes # intentional"))
    }

    func testEnablingForwardingOnSavedHostRequiresConfirmationWithoutRecreatingKey() async throws {
        let tokenPath = agentValue.replacing("~/", with: "%d/")
        let original = """
        IdentityAgent \(tokenPath)
        Host demo
            IdentityFile ~/missing.pub
            IdentityAgent \(agentValue)
        Host prod
            ForwardAgent yes

        """
        let config = try makeFile("config", contents: original)
        let model = try makeModel(readOnly: false)
        let entry = try XCTUnwrap(SSHConfigDocument.load(fromDirectory: directory.path).entries.first)
        let properties = entry.editableProperties
        var request = SSHConfigHostSaveRequest(host: "demo", properties: properties)
        XCTAssertFalse(SSHConfigMutation.update(entry: entry, request: request).needsAgentCheck)
        for rename in [true, false] {
            request = SSHConfigHostSaveRequest(host: rename ? "prod" : "demo", properties: properties)
            if !rename { request.properties.append(.init(name: "ForwardAgent", value: "yes")) }
            do {
                try await model.updateConfigHost(entry, with: request)
                XCTFail("Expected a warning without a new key selection")
            } catch let warnings as SSHConfigAgentWarnings {
                XCTAssertEqual(warnings, .init(forwardsAgent: true))
                request.confirmedAgentWarnings = warnings
            }
            XCTAssertEqual(try String(contentsOf: config, encoding: .utf8), original)
        }
        try await model.updateConfigHost(entry, with: request)
        let saved = try XCTUnwrap(SSHConfigDocument.load(fromDirectory: directory.path).entries.first)
        XCTAssertTrue(saved.fields.contains { $0.normalizedName == "forwardagent" && $0.value == "yes" })
        XCTAssertFalse(fileManager.fileExists(atPath: directory.appending(path: "agent-keys").path))
    }

    func testWarningRequiresConfirmationBeforeWritingAndIsRecheckedOnRetry() async throws {
        let provider = PausingAgent()
        var saves = 0
        provider.afterSave = { saves += 1 }
        let model = try makeModel(readOnly: false, agentKeyProvider: provider)
        let config = try makeFile("config", contents: "Host *\n    IdentityAgent none\n")
        var request = SSHConfigHostSaveRequest(host: "demo", properties: [
            .init(name: "IdentityFile", value: OnePasswordAgent.identityFilePath(for: serverKey, inDirectory: directory.path)),
            .init(name: "IdentityAgent", value: agentValue)
        ], agentKeys: [serverKey])

        for forwarding in [false, true] {
            if forwarding {
                try Data("ForwardAgent yes\n".utf8).write(to: config)
            }
            let original = try Data(contentsOf: config)
            do {
                try await model.addConfigHost(request)
                XCTFail("Expected an agent warning before any write")
            } catch let warnings as SSHConfigAgentWarnings {
                XCTAssertEqual(warnings.forwardsAgent, forwarding)
                XCTAssertEqual(warnings.shadowsAgent, !forwarding)
                request.confirmedAgentWarnings = warnings
            }
            XCTAssertEqual(saves, 0)
            XCTAssertEqual(try Data(contentsOf: config), original)
            XCTAssertEqual(try fileManager.contentsOfDirectory(atPath: directory.path), ["config"])
            XCTAssertNil(model.configErrorMessage)
        }

        try await model.addConfigHost(request)
        XCTAssertEqual(saves, 1)
        XCTAssertTrue(try String(contentsOf: config, encoding: .utf8).contains("Host demo"))
        XCTAssertTrue(fileManager.fileExists(atPath: publicKeyURL(serverKey).path))
    }

    func testNewTextIsTranslated() throws {
        let suite = "OnePasswordAgentTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let localization = L10n(suiteName: suite)
        let texts: [LocalizedStringResource] = [
            "Select SSH Key…",
            "Choose a local key or use \(SSHAgentProvider.onePassword.displayName).",
            "All Sources", "Local Keys", "Key Source", "SSH Parameters", "Add Another…", "Replace…",
            "Refresh",
            "SSH key from \(SSHAgentProvider.onePassword.displayName)", "Key not found",
            "No SSH keys available",
            "Show Key Picker",
            "Search SSH keys",
            "Public key file missing. Select the key again to restore it.",
            "Unable to verify the public key file.",
            "The public key file does not match the agent key.",
            "This key is already assigned to this host.",
            "Choose this key from \(SSHAgentProvider.onePassword.displayName) in the SSH key picker.",
            "Unable to select the SSH key file. \("Error")",
            "This path contains a line break or an SSH variable. Choose another file.",
            "Use the 1Password agent for this host?",
            "Use 1Password Agent",
            "Save these SSH agent settings?",
            "Save Anyway",
            "An earlier IdentityAgent setting takes precedence. Change the first matching rule to use 1Password.",
            "ForwardAgent is enabled. While connected, the remote host can request authentication through your 1Password agent. To prevent this, disable agent forwarding in the first matching rule.",
            "Saving will undo only the automatic SSH settings for 1Password.",
            "SSH uses one agent per host. This replaces the current agent setting, and keys on this host that come from another agent will stop working.",
            "IdentityAgent still points to 1Password. If this host no longer uses 1Password, remove IdentityAgent in the manual editor.",
            "\("x") already exists and holds a different key. Move or delete it, then save again.",
            "\("x") must be a normal folder, not a link or a file. Move or delete it, then save again."
        ]

        for text in texts {
            let translations = ["en", "ru", "zh-Hans"].map { language in
                localization.language = language
                return localization.resolve(text)
            }
            XCTAssertEqual(Set(translations).count, 3, translations[0])
        }
    }

    private func makeModel(
        readOnly: Bool,
        sshDirectory: URL? = nil,
        includeSubfolders: Bool = false,
        agentKeyProvider: any SSHAgentKeyProviding = OnePasswordAgent()
    ) throws -> AppModel {
        let suite = "OnePasswordAgentTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(userDefaults: defaults)
        preferences.setSSHDirectoryPath((sshDirectory ?? directory).path)
        preferences.setIncludeSubfolders(includeSubfolders)
        preferences.setReadOnlyModeEnabled(readOnly)
        return AppModel(dependencies: AppModelDependencies(
            keyStorage: SSHKeyStorage(keyStore: SSHKeyStore()),
            configStorage: SSHConfigStorage(),
            agentKeyProvider: agentKeyProvider,
            keyActions: SSHKeyFileActions(),
            preferences: preferences
        ))
    }

    private func publicKeyURL(_ key: SSHAgentKey) -> URL {
        directory.appending(path: "agent-keys/\(key.fileName)")
    }

    private func contents(of key: SSHAgentKey) throws -> String {
        try String(contentsOf: publicKeyURL(key), encoding: .utf8)
    }

    private func assertThrows<E: Error & Equatable>(_ expected: E, _ operation: () async throws -> Void) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)")
        } catch {
            XCTAssertEqual(error as? E, expected, "\(error)")
        }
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

/// An `ssh-ed25519` public key blob filled with one byte.
private func keyData(_ byte: UInt8) -> Data {
    Data([0, 0, 0, 11]) + Data("ssh-ed25519".utf8) + Data([0, 0, 0, 32]) + Data(repeating: byte, count: 32)
}

/// Runs a step between saving the keys and writing the config.
private nonisolated final class PausingAgent: @unchecked Sendable, SSHAgentKeyProviding {
    @MainActor var afterSave: () -> Void = {}

    func loadKeys(inDirectory directoryPath: String, savedPaths: [String]) async -> SSHAgentSource {
        SSHAgentSource(provider: .onePassword, status: .ready, options: [])
    }

    func savePublicKeys(_ keys: [SSHAgentKey], inDirectory directoryPath: String) async throws -> SSHSavedAgentKeys {
        let saved = try await OnePasswordAgent().savePublicKeys(keys, inDirectory: directoryPath)
        await MainActor.run { afterSave() }
        return saved
    }

    func removePublicKeys(_ savedKeys: SSHSavedAgentKeys) async {
        await OnePasswordAgent().removePublicKeys(savedKeys)
    }
}
