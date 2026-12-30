import Darwin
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

    /// `IdentityFile` path for a key saved in the given SSH directory. It uses
    /// the physical folder, as the key scan does, so renaming the file in the
    /// key list also finds this path in the config.
    static func identityFilePath(for key: SSHAgentKey, inDirectory directoryPath: String) -> String {
        let directory = SSHWorkspacePath.physicalPath(for: SSHWorkspacePath.normalizeDirectoryPath(directoryPath))
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return SSHWorkspacePath.abbreviate(
            "\(directory == "/" ? "" : directory)/\(publicKeyFolderName)/\(key.fileName)",
            homePaths: SSHWorkspacePath.homePaths(for: home)
        )
    }

    /// Follows links, because 1Password suggests `~/.1password/agent.sock` as
    /// a shorter path to the same socket.
    static func isSocketValue(_ value: String, socketPath: String = Self.socketPath) -> Bool {
        guard let path = SSHConfigDocument.sshConfigValue(in: value.trimmingCharacters(in: .whitespacesAndNewlines)[...])?.value else {
            return false
        }
        return SSHWorkspacePath.physicalPath(for: (path as NSString).expandingTildeInPath)
            == SSHWorkspacePath.physicalPath(for: (socketPath as NSString).expandingTildeInPath)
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

        var seenKeys = Set<Data>()
        return result.standardOutput
            .split(whereSeparator: \.isNewline)
            .compactMap { SSHAgentKey(publicKeyLine: String($0)) }
            .filter { seenKeys.insert($0.keyData).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @concurrent
    func savePublicKeys(_ keys: [SSHAgentKey], inDirectory directoryPath: String) async throws -> SSHSavedAgentKeys {
        guard !keys.isEmpty else {
            return SSHSavedAgentKeys()
        }

        let workspacePath = SSHWorkspacePath.normalizeDirectoryPath(directoryPath)
        let workspace = try Self.openWorkspace(at: workspacePath)
        defer { Darwin.close(workspace) }

        var savedKeys = SSHSavedAgentKeys(directoryPath: workspacePath)
        savedKeys.didCreateFolder = mkdirat(workspace, Self.publicKeyFolderName, 0o700) == 0
        guard savedKeys.didCreateFolder || errno == EEXIST else {
            throw Self.lastError()
        }

        do {
            let folderPath = "\(workspacePath)/\(Self.publicKeyFolderName)"
            let folder = try Self.openPublicKeyFolder(in: workspace, path: folderPath)
            defer { Darwin.close(folder) }
            for key in keys {
                if let fileID = try Self.createPublicKeyFile(for: key, in: folder, folderPath: folderPath) {
                    savedKeys.files[key.fileName] = fileID
                }
            }
            return savedKeys
        } catch {
            await removePublicKeys(savedKeys)
            throw error
        }
    }

    @concurrent
    func removePublicKeys(_ savedKeys: SSHSavedAgentKeys) async {
        guard savedKeys.didCreateFolder || !savedKeys.files.isEmpty,
              let workspace = try? Self.openWorkspace(at: savedKeys.directoryPath) else {
            return
        }
        defer { Darwin.close(workspace) }

        if let folder = try? Self.openPublicKeyFolder(in: workspace, path: savedKeys.directoryPath) {
            defer { Darwin.close(folder) }
            for (name, fileID) in savedKeys.files {
                var status = stat()
                guard fstatat(folder, name, &status, AT_SYMLINK_NOFOLLOW) == 0,
                      fileID == .init(device: status.st_dev, inode: status.st_ino) else {
                    continue
                }
                unlinkat(folder, name, 0)
            }
        }

        if savedKeys.didCreateFolder {
            // Fails, as it should, when the folder holds anything else.
            unlinkat(workspace, Self.publicKeyFolderName, AT_REMOVEDIR)
        }
    }
}

// Every step below works on an open folder instead of a path. A link swapped
// in between two steps cannot send a write outside the SSH directory.
private extension OnePasswordAgent {
    static func openWorkspace(at path: String) throws -> Int32 {
        // The SSH directory itself may be a link, for example to a dotfiles folder.
        let descriptor = Darwin.open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw lastError()
        }
        return descriptor
    }

    static func openPublicKeyFolder(in workspace: Int32, path: String) throws -> Int32 {
        let descriptor = openat(workspace, publicKeyFolderName, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw [ELOOP, ENOTDIR].contains(errno) ? SSHAgentKeyError.unsafePublicKeyFolder(path) : lastError()
        }
        return descriptor
    }

    /// Returns `nil` when the same key is already there.
    static func createPublicKeyFile(
        for key: SSHAgentKey,
        in folder: Int32,
        folderPath: String
    ) throws -> SSHSavedAgentKeys.FileID? {
        let descriptor = openat(folder, key.fileName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            guard errno == EEXIST else {
                throw lastError()
            }
            guard let existingKey = publicKey(named: key.fileName, in: folder), existingKey.hasSameKey(as: key) else {
                throw SSHAgentKeyError.publicKeyFileConflict("\(folderPath)/\(key.fileName)")
            }
            return nil
        }

        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            var status = stat()
            guard fstat(descriptor, &status) == 0 else {
                throw lastError()
            }
            try file.write(contentsOf: Data("\(key.publicKeyLine)\n".utf8))
            try file.close()
            return .init(device: status.st_dev, inode: status.st_ino)
        } catch {
            unlinkat(folder, key.fileName, 0)
            throw error
        }
    }

    static func publicKey(named name: String, in folder: Int32) -> SSHAgentKey? {
        let descriptor = openat(folder, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            return nil
        }

        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              let contents = try? file.read(upToCount: 64 * 1024) else {
            return nil
        }
        return SSHAgentKey(publicKeyLine: String(decoding: contents, as: UTF8.self))
    }

    static func lastError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
