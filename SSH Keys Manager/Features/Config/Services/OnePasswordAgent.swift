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
            savedKeys.folderID = try Self.fileID(of: folder)
            for key in keys {
                if let file = try Self.createPublicKeyFile(for: key, in: folder, folderPath: folderPath) {
                    savedKeys.files[key.fileName] = file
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
              let folderID = savedKeys.folderID,
              let workspace = try? Self.openWorkspace(at: savedKeys.directoryPath) else {
            return
        }
        defer { Darwin.close(workspace) }

        guard let folder = try? Self.openPublicKeyFolder(in: workspace, path: savedKeys.directoryPath) else {
            return
        }
        defer { Darwin.close(folder) }
        guard (try? Self.fileID(of: folder)) == folderID else {
            return
        }
        for (name, file) in savedKeys.files {
            Self.removeUnchangedFile(file, named: name, in: folder)
        }

        if savedKeys.didCreateFolder, Self.matches(folderID, named: Self.publicKeyFolderName, in: workspace) {
            // Fails, as it should, when the folder holds anything else.
            unlinkat(workspace, Self.publicKeyFolderName, AT_REMOVEDIR)
        }
    }
}

// Every step below works on an open folder instead of a path. A link swapped
// in between two steps cannot send a write outside the SSH directory.
private extension OnePasswordAgent {
    static func fileID(of descriptor: Int32) throws -> SSHSavedAgentKeys.FileID {
        var status = stat()
        guard fstat(descriptor, &status) == 0 else {
            throw lastError()
        }
        return .init(status)
    }

    static func matches(_ id: SSHSavedAgentKeys.FileID, named name: String, in folder: Int32) -> Bool {
        var status = stat()
        return fstatat(folder, name, &status, AT_SYMLINK_NOFOLLOW) == 0 && id == .init(status)
    }

    static func removeUnchangedFile(_ file: SSHSavedAgentKeys.File, named name: String, in folder: Int32) {
        // An in-place edit keeps the inode. Compare every byte, including comments.
        guard readFile(named: name, in: folder, limit: file.contents.count) == file,
              matches(file.id, named: name, in: folder) else {
            return
        }
        unlinkat(folder, name, 0)
    }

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
    ) throws -> SSHSavedAgentKeys.File? {
        let descriptor = openat(folder, key.fileName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            guard errno == EEXIST else {
                throw lastError()
            }
            guard let existing = readFile(named: key.fileName, in: folder, limit: 64 * 1024),
                  let existingKey = SSHAgentKey(publicKeyLine: String(decoding: existing.contents, as: UTF8.self)),
                  existingKey.hasSameKey(as: key) else {
                throw SSHAgentKeyError.publicKeyFileConflict("\(folderPath)/\(key.fileName)")
            }
            return nil
        }

        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        let id = try fileID(of: descriptor)
        let contents = Data("\(key.publicKeyLine)\n".utf8)
        do {
            try file.write(contentsOf: contents)
            try file.close()
            return .init(id: id, contents: contents)
        } catch {
            // A failed write may have produced only a prefix.
            let count = (try? file.offset()).map { Int(clamping: $0) } ?? contents.count
            removeUnchangedFile(.init(id: id, contents: contents.prefix(count)), named: key.fileName, in: folder)
            throw error
        }
    }

    static func readFile(named name: String, in folder: Int32, limit: Int) -> SSHSavedAgentKeys.File? {
        let descriptor = openat(folder, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            return nil
        }

        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              status.st_size <= limit,
              let contents = try? (file.read(upToCount: limit + 1) ?? Data()),
              contents.count == status.st_size else {
            return nil
        }
        return .init(id: .init(status), contents: contents)
    }

    static func lastError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
