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
        identityFilePath(fileName: key.fileName, inDirectory: directoryPath)
    }

    private static func identityFilePath(fileName: String, inDirectory directoryPath: String) -> String {
        let directory = SSHWorkspacePath.physicalPath(for: SSHWorkspacePath.normalizeDirectoryPath(directoryPath))
        return SSHWorkspacePath.identityPath(
            "\(directory == "/" ? "" : directory)/\(publicKeyFolderName)/\(fileName)"
        )
    }

    /// Follows links, because 1Password suggests `~/.1password/agent.sock` as
    /// a shorter path to the same socket.
    static func isSocketValue(_ value: String, socketPath: String = Self.socketPath, forForwarding: Bool = false) -> Bool {
        guard var path = SSHConfigDocument.sshConfigValue(in: value.trimmingCharacters(in: .whitespacesAndNewlines)[...])?.value else {
            return false
        }
        // IdentityAgent supports home directory tokens. ForwardAgent uses a literal socket path.
        if !forForwarding {
            for token in ["%d", "${HOME}"] where path.hasPrefix(token + "/") {
                path = "~" + path.dropFirst(token.count)
            }
        }
        return SSHWorkspacePath.physicalPath(for: (path as NSString).expandingTildeInPath)
            == SSHWorkspacePath.physicalPath(for: (socketPath as NSString).expandingTildeInPath)
    }

    @concurrent
    func loadKeys(inDirectory directoryPath: String, savedPaths: [String] = []) async -> SSHAgentSource {
        var source = await listKeys(inDirectory: directoryPath)
        let paths = Set(savedPaths.map(SSHWorkspacePath.identityPath))
        Self.verifySavedKeys(paths, inDirectory: directoryPath, source: &source)
        return source
    }

    /// A listing describes the agent, not the public file OpenSSH will use for this host.
    private static func verifySavedKeys(
        _ paths: Set<String>, inDirectory directoryPath: String, source: inout SSHAgentSource
    ) {
        let directory = SSHWorkspacePath.normalizeDirectoryPath(directoryPath)
        let candidates = paths.filter { path in
            SSHAgentProvider.savedProvider(for: path) == source.provider &&
                identityFilePath(fileName: (path as NSString).lastPathComponent, inDirectory: directory) == path
        }
        guard !candidates.isEmpty else { return }
        guard let workspace = try? openWorkspace(at: directory) else {
            for path in candidates { source.savedFileIssues[path] = .unverifiable }
            return
        }
        defer { Darwin.close(workspace) }
        let folder: Int32
        do {
            folder = try openPublicKeyFolder(in: workspace, path: "\(directory)/\(publicKeyFolderName)")
        } catch {
            let missing = (error as? POSIXError)?.code == .ENOENT
            for path in candidates { source.savedFileIssues[path] = missing ? .missing : .unverifiable }
            return
        }
        defer { Darwin.close(folder) }

        for path in candidates.sorted() {
            let name = (path as NSString).lastPathComponent
            guard let key = readPublicKey(named: name, in: folder, provider: source.provider) else {
                var status = stat()
                let missing = fstatat(folder, name, &status, AT_SYMLINK_NOFOLLOW) != 0 && errno == ENOENT
                source.savedFileIssues[path] = missing ? .missing : .unverifiable
                continue
            }
            if let listed = source.options.first(where: { $0.value == path })?.agentKey {
                guard key.hasSameKey(as: listed) else {
                    source.savedFileIssues[path] = .mismatch
                    continue
                }
            } else if key.fileName != name {
                source.savedFileIssues[path] = .unverifiable
                continue
            }
            source.savedOptions.append(.init(keyName: "", value: path, algorithm: key.algorithm, fingerprint: key.fingerprint))
        }
    }

    private func listKeys(inDirectory directoryPath: String) async -> SSHAgentSource {
        let provider = SSHAgentProvider.onePassword
        guard FileManager.default.fileExists(atPath: socketURL.path) else {
            return SSHAgentSource(provider: provider, status: .unavailable, options: [])
        }

        guard let result = try? await ProcessRunner.run(
            executableURL: sshAddURL,
            arguments: ["-L"],
            environment: ["SSH_AUTH_SOCK": socketURL.path],
            timeout: 10
        ) else {
            return SSHAgentSource(provider: provider, status: .failed, options: [])
        }

        // OpenSSH exits 1 both for an empty agent and for listing errors.
        let output = result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.terminationStatus == 1, output == "The agent has no identities." {
            return SSHAgentSource(provider: provider, status: .ready, options: [])
        }
        guard result.terminationStatus == 0 else {
            let status: SSHAgentStatus = result.terminationStatus == 2 ? .unavailable : .failed
            return SSHAgentSource(provider: provider, status: status, options: [])
        }

        var seenKeys = Set<Data>()
        let options = output
            .split(whereSeparator: \.isNewline)
            .compactMap { SSHAgentKey(publicKeyLine: String($0), provider: provider) }
            .filter { seenKeys.insert($0.keyData).inserted }
            .map { key in
                SSHConfigIdentityFileOption(
                    keyName: key.name,
                    value: Self.identityFilePath(for: key, inDirectory: directoryPath),
                    agentKey: key
                )
            }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        let status: SSHAgentStatus = !output.isEmpty && options.isEmpty ? .failed : .ready
        return SSHAgentSource(provider: provider, status: status, options: options)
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

        if savedKeys.didCreateFolder, Self.isEmptyDirectory(folder) {
            Self.removeIfUnchanged(named: Self.publicKeyFolderName, in: workspace, isDirectory: true) { name in
                Self.matches(folderID, named: name, in: workspace)
            }
        }
    }

    /// Claim the entry before removing it. A writer may have replaced it since
    /// the first check, or may reuse its original name while we verify it.
    static func removeIfUnchanged(
        named name: String,
        in folder: Int32,
        isDirectory: Bool = false,
        matchesSavedEntry: (String) -> Bool
    ) {
        guard matchesSavedEntry(name) else { return }
        let temporaryName = ".\(name).rollback-\(UUID().uuidString)"
        let exclusive = UInt32(RENAME_EXCL)
        guard renameatx_np(folder, name, folder, temporaryName, exclusive) == 0 else { return }

        guard matchesSavedEntry(temporaryName),
              unlinkat(folder, temporaryName, isDirectory ? AT_REMOVEDIR : 0) == 0 else {
            // If the original name is taken, preserve both entries.
            renameatx_np(folder, temporaryName, folder, name, exclusive)
            return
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
        removeIfUnchanged(named: name, in: folder) { candidate in
            readFile(named: candidate, in: folder, limit: file.contents.count) == file
                && matches(file.id, named: candidate, in: folder)
        }
    }

    /// Avoid even temporarily moving a directory that contains unrelated files.
    static func isEmptyDirectory(_ folder: Int32) -> Bool {
        let descriptor = dup(folder)
        guard descriptor >= 0 else { return false }
        guard let stream = fdopendir(descriptor) else {
            Darwin.close(descriptor)
            return false
        }
        defer { closedir(stream) }
        while true {
            errno = 0
            guard let entry = readdir(stream) else { return errno == 0 }
            let name = withUnsafeBytes(of: entry.pointee.d_name) {
                String(decoding: $0.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self)
            }
            if name != "." && name != ".." { return false }
        }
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
            guard let existingKey = readPublicKey(named: key.fileName, in: folder, provider: key.provider),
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

    static func readPublicKey(named name: String, in folder: Int32, provider: SSHAgentProvider) -> SSHAgentKey? {
        guard let file = readFile(named: name, in: folder, limit: 64 * 1024),
              let line = String(data: file.contents, encoding: .utf8)?.trimmingCharacters(in: .newlines),
              !line.contains(where: \.isNewline), !line.contains("\0") else { return nil }
        return SSHAgentKey(publicKeyLine: line, provider: provider)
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
