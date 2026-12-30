import Foundation

/// Lists the keys of the 1Password SSH agent and saves their public halves.
/// Only `ssh-add -L` is used, which returns public keys.
nonisolated struct OnePasswordAgent: SSHAgentKeyProviding {
    static let socketPath = "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
    /// Not "1password": 1Password owns `~/.ssh/1Password` and may delete it,
    /// and both names are the same folder on a case-insensitive disk.
    static let publicKeyFolderName = "agent-keys"

    private let socketURL: URL
    private let sshAddURL: URL

    init(
        socketURL: URL = URL(filePath: (Self.socketPath as NSString).expandingTildeInPath),
        sshAddURL: URL = URL(filePath: "/usr/bin/ssh-add")
    ) {
        self.socketURL = socketURL
        self.sshAddURL = sshAddURL
    }

    /// `IdentityFile` value for a key saved in the given SSH directory.
    static func identityFileValue(for key: SSHAgentKey, inDirectory directoryPath: String) -> String {
        let directory = SSHWorkspacePath.displayPath(for: directoryPath)
        return SSHWorkspacePath.configValue(
            for: "\(directory == "/" ? "" : directory)/\(publicKeyFolderName)/\(key.fileName)"
        )
    }

    static func isSocketValue(_ value: String) -> Bool {
        let path = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        return (path as NSString).expandingTildeInPath == (socketPath as NSString).expandingTildeInPath
    }

    func loadKeys() async -> [SSHAgentKey] {
        guard FileManager.default.fileExists(atPath: socketURL.path) else {
            return []
        }

        // ssh-add exits with an error when the agent is off or has no keys.
        // Both mean there is nothing to offer.
        guard let result = try? await ProcessRunner.run(
            executableURL: sshAddURL,
            arguments: ["-L"],
            environment: ["SSH_AUTH_SOCK": socketURL.path],
            timeout: 10
        ), result.terminationStatus == 0 else {
            return []
        }

        return result.standardOutput
            .split(whereSeparator: \.isNewline)
            .compactMap { SSHAgentKey(publicKeyLine: String($0)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func savePublicKeys(_ keys: [SSHAgentKey], inDirectory directoryPath: String) async throws {
        guard !keys.isEmpty else {
            return
        }

        let folderURL = URL(
            filePath: SSHWorkspacePath.normalizeDirectoryPath(directoryPath),
            directoryHint: .isDirectory
        ).appending(path: Self.publicKeyFolderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folderURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )

        for key in keys {
            let fileURL = folderURL.appending(path: key.fileName, directoryHint: .notDirectory)
            do {
                try Data("\(key.publicKeyLine)\n".utf8).write(to: fileURL, options: .withoutOverwriting)
            } catch CocoaError.fileWriteFileExists {
                let contents = try String(contentsOf: fileURL, encoding: .utf8)
                guard let existingKey = SSHAgentKey(publicKeyLine: contents), existingKey.hasSameKey(as: key) else {
                    throw SSHAgentKeyError.publicKeyFileConflict(fileURL.path)
                }
            }
        }
    }
}
