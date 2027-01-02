import CryptoKit
import Darwin
import Foundation

struct SSHKeyStore: @unchecked Sendable {
    nonisolated(unsafe) private let fileManager: FileManager
    nonisolated private let sshKeygenURL: URL

    nonisolated init(
        fileManager: FileManager = .default,
        sshKeygenURL: URL = URL(filePath: "/usr/bin/ssh-keygen")
    ) {
        self.fileManager = fileManager
        self.sshKeygenURL = sshKeygenURL
    }

    nonisolated func updatingSSHKeygenURL(_ sshKeygenURL: URL) -> Self {
        Self(fileManager: fileManager, sshKeygenURL: sshKeygenURL)
    }

    nonisolated func loadKeys(
        from directoryPath: String,
        scanOptions: SSHKeyScanOptions = .default
    ) throws -> SSHKeyInventory {
        let directoryURL = expandedDirectoryURL(for: directoryPath)
        let scannedFiles = try scanKeyFiles(in: directoryURL, scanOptions: scanOptions)
        let regularFileURLs = scannedFiles.map(\.url)
        let relativeDirectoryByFilePath = Dictionary(
            scannedFiles.map { ($0.url.path, $0.relativeDirectory) },
            uniquingKeysWith: { first, _ in first }
        )
        let relativeDirectory: (URL) -> String? = { url in
            guard let relativeDirectory = relativeDirectoryByFilePath[url.path],
                  !relativeDirectory.isEmpty else {
                return nil
            }

            return relativeDirectory
        }
        var pairedPublicKeyPaths = Set<String>()
        var pairedPrivateKeyPaths = Set<String>()

        let completePairs = regularFileURLs.compactMap { privateKeyURL -> SSHKeyItem? in
            guard privateKeyURL.pathExtension != "pub" else {
                return nil
            }

            let publicKeyURL = privateKeyURL.appendingPathExtension("pub")
            guard let item = completePairItem(
                privateKeyURL: privateKeyURL,
                publicKeyURL: publicKeyURL,
                relativeDirectory: relativeDirectory(privateKeyURL)
            ) else {
                return nil
            }

            pairedPrivateKeyPaths.insert(privateKeyURL.path)
            pairedPublicKeyPaths.insert(publicKeyURL.path)
            return item
        }

        let otherKeys = regularFileURLs.compactMap { fileURL -> SSHKeyItem? in
            guard !pairedPrivateKeyPaths.contains(fileURL.path), !pairedPublicKeyPaths.contains(fileURL.path) else {
                return nil
            }

            return standaloneKeyItem(for: fileURL, relativeDirectory: relativeDirectory(fileURL))
        }

        return SSHKeyInventory(completePairs: completePairs, otherKeys: otherKeys)
    }

    nonisolated func delete(_ key: SSHKeyItem) throws {
        // A stale captured item (files removed externally) must not read
        // as a successful deletion (round 9 G3): the destructive action
        // fails loudly like every other key operation, instead of showing
        // a success banner for a no-op.
        guard try removeKeyFiles(at: key.pathsToDelete) else {
            throw SSHKeyStoreError.noKeyFilesToDelete
        }
    }

    nonisolated func updateComment(for key: SSHKeyItem, comment: String) throws {
        guard let publicKeyPath = key.publicKeyPath else {
            throw SSHKeyStoreError.commentRequiresPublicKey
        }

        let publicKeyURL = URL(filePath: publicKeyPath)
        guard
            let contents = try? String(contentsOf: publicKeyURL, encoding: .utf8),
            let line = contents.split(whereSeparator: \.isNewline).first
        else {
            throw SSHKeyStoreError.invalidPublicKey
        }

        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2, isSupportedPublicKeyType(String(parts[0])) else {
            throw SSHKeyStoreError.invalidPublicKey
        }

        let normalizedComment = comment
            .replacing("\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let updatedLine: String
        if normalizedComment.isEmpty {
            updatedLine = "\(parts[0]) \(parts[1])"
        } else {
            updatedLine = "\(parts[0]) \(parts[1]) \(normalizedComment)"
        }

        try "\(updatedLine)\n".write(to: publicKeyURL, atomically: true, encoding: .utf8)
    }

    nonisolated func changePassphrase(
        for key: SSHKeyItem,
        oldPassphrase: String,
        newPassphrase: String
    ) async throws {
        guard let privateKeyPath = key.privateKeyPath else {
            throw SSHKeyStoreError.passphraseChangeRequiresPrivateKey
        }

        let privateKeyURL = URL(filePath: privateKeyPath)
        guard fileManager.fileExists(atPath: privateKeyURL.path) else {
            throw SSHKeyStoreError.keyFileMissing(privateKeyURL.path)
        }

        try await runSSHKeygenPassphraseChange(
            privateKeyURL: privateKeyURL,
            oldPassphrase: oldPassphrase,
            newPassphrase: newPassphrase
        )
    }

    nonisolated func rename(_ key: SSHKeyItem, to newName: String) throws -> SSHKeyRenameResult {
        let normalizedName = try normalizedKeyName(newName)
        let sourceURLs = key.pathsToRename.map { URL(filePath: $0) }
        guard !sourceURLs.isEmpty else {
            throw SSHKeyStoreError.noKeyFilesToRename
        }

        let primaryURL = URL(filePath: key.filePath)
        let targetDirectoryURL = primaryURL.deletingLastPathComponent()
        let targetPrimaryURL = targetDirectoryURL.appending(
            path: targetName(for: key, normalizedName: normalizedName)
        )
        let targetURLs = targetURLs(
            for: key,
            normalizedName: normalizedName,
            targetPrimaryURL: targetPrimaryURL
        )

        try validateRenameTargets(sourceURLs: sourceURLs, targetURLs: targetURLs)

        var movedPairs: [(source: URL, target: URL)] = []
        do {
            for (sourceURL, targetURL) in zip(sourceURLs, targetURLs) where sourceURL.path != targetURL.path {
                try fileManager.moveItem(at: sourceURL, to: targetURL)
                movedPairs.append((source: sourceURL, target: targetURL))
            }

            return SSHKeyRenameResult(
                keyID: targetPrimaryURL.path,
                pathReplacements: Dictionary(
                    uniqueKeysWithValues: zip(sourceURLs.map(\.path), targetURLs.map(\.path))
                )
            )
        } catch {
            for movedPair in movedPairs.reversed() where fileManager.fileExists(atPath: movedPair.target.path) {
                try? fileManager.moveItem(at: movedPair.target, to: movedPair.source)
            }

            throw error
        }
    }

    nonisolated func duplicate(_ key: SSHKeyItem, to newName: String) throws -> String {
        let normalizedName = try normalizedKeyName(newName)
        let sourceURLs = key.pathsToRename.map { URL(filePath: $0) }
        guard !sourceURLs.isEmpty else {
            throw SSHKeyStoreError.noKeyFilesToRename
        }

        let primaryURL = URL(filePath: key.filePath)
        let targetDirectoryURL = primaryURL.deletingLastPathComponent()
        let targetPrimaryURL = targetDirectoryURL.appending(
            path: targetName(for: key, normalizedName: normalizedName)
        )
        let targetURLs = targetURLs(
            for: key,
            normalizedName: normalizedName,
            targetPrimaryURL: targetPrimaryURL
        )

        try validateDuplicateTargets(sourceURLs: sourceURLs, targetURLs: targetURLs)

        var copiedURLs: [URL] = []
        do {
            for (sourceURL, targetURL) in zip(sourceURLs, targetURLs) {
                try fileManager.copyItem(at: sourceURL, to: targetURL)
                copiedURLs.append(targetURL)
            }

            return targetPrimaryURL.path
        } catch {
            _ = try? removeKeyFiles(at: copiedURLs.reversed().map(\.path))

            throw error
        }
    }

    nonisolated func generateKey(
        _ request: SSHKeyGenerationRequest,
        in directoryPath: String,
        authorizeWrite: @MainActor @Sendable () throws -> Void = {}
    ) async throws -> String {
        let normalizedName = try normalizedGeneratedKeyName(request.fileName)
        let executable = try await validatedSSHKeygenURL(for: request.keyType)
        // Recheck after the asynchronous probe, before creating any files.
        let (privateKey, publicKey, staging) = try await MainActor.run {
            try authorizeWrite()
            try Task.checkCancellation()
            let directory = try preparedSSHDirectoryURL(for: directoryPath)
            let privateKey = directory.appending(path: normalizedName)
            let publicKey = privateKey.appendingPathExtension("pub")
            try validateGeneratedKeyTargets(privateKeyURL: privateKey, publicKeyURL: publicKey)
            let staging = directory.appending(path: ".keygen-\(UUID().uuidString)", directoryHint: .isDirectory)
            try fileManager.createDirectory(
                at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]
            )
            return (privateKey, publicKey, staging)
        }
        let stagedPrivate = staging.appending(path: "key")
        let stagedPublic = stagedPrivate.appendingPathExtension("pub")
        defer {
            Darwin.unlink(stagedPrivate.path)
            Darwin.unlink(stagedPublic.path)
            Darwin.rmdir(staging.path)
        }

        try await runSSHKeygen(at: executable, request: request, privateKeyURL: stagedPrivate)
        try validateGeneratedFiles([stagedPrivate, stagedPublic])
        guard let generated = readPublicKey(at: stagedPublic),
              let line = generated.line,
              generated.type == request.keyType.publicKeyAlgorithm,
              readPrivateKeyMetadata(at: stagedPrivate) != nil
        else {
            throw SSHKeyStoreError.invalidPublicKey
        }
        // Derive the public half with the same tool. Never expose its terminal
        // transcript, which can include the passphrase or a prompt.
        let derived = try await ProcessRunner.runWithPseudoTerminal(
            executableURL: executable, arguments: ["-y", "-f", stagedPrivate.path],
            responses: [request.passphrase ?? ""], separateStandardOutput: true
        )
        let expected = line.split(separator: " ").prefix(2)
        guard derived.terminationStatus == 0,
              let lastLine = derived.standardOutput.split(whereSeparator: \.isNewline).last,
              lastLine.split(separator: " ").prefix(2).elementsEqual(expected)
        else {
            throw SSHKeyStoreError.invalidPublicKey
        }
        // Keep authorization and both exclusive renames in one main-actor turn.
        try await MainActor.run {
            try authorizeWrite()
            try Task.checkCancellation()
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: stagedPrivate.path)
            try fileManager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: stagedPublic.path)
            try publishGeneratedPair(
                stagedPrivate: stagedPrivate, stagedPublic: stagedPublic,
                privateKey: privateKey, publicKey: publicKey
            )
        }
        return privateKey.path
    }

    nonisolated private func publishGeneratedPair(
        stagedPrivate: URL, stagedPublic: URL, privateKey: URL, publicKey: URL
    ) throws {
        // Publish the public half first. If the private name was taken, only
        // roll back our own public file, never a replacement at that path.
        var published = stat()
        guard lstat(stagedPublic.path, &published) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        try publishGeneratedFile(stagedPublic, at: publicKey)
        do {
            try publishGeneratedFile(stagedPrivate, at: privateKey)
        } catch {
            var current = stat()
            if lstat(publicKey.path, &current) == 0,
               current.st_dev == published.st_dev, current.st_ino == published.st_ino {
                Darwin.unlink(publicKey.path)
            }
            throw error
        }
    }

    nonisolated private func publishGeneratedFile(_ source: URL, at destination: URL) throws {
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            let code = errno
            if code == EEXIST {
                throw SSHKeyStoreError.keyNameAlreadyExists(destination.lastPathComponent)
            }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    nonisolated func availableKeyName(for baseName: String, in directoryPath: String) throws -> String {
        let normalizedBaseName = try normalizedGeneratedKeyName(baseName)
        let existingFileNames = try existingKeyFileNames(in: directoryPath)
        var candidate = normalizedBaseName
        var suffix = 1

        while generatedKeyFilesExist(named: candidate, existingFileNames: existingFileNames) {
            candidate = "\(normalizedBaseName)_\(suffix)"
            suffix += 1
        }

        return candidate
    }

    nonisolated func existingKeyFileNames(in directoryPath: String) throws -> Set<String> {
        let directoryURL = expandedDirectoryURL(for: directoryPath)
        let fileURLs = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        return Set(
            fileURLs
                .filter { isRegularFile($0) }
                .map(\.lastPathComponent)
        )
    }

    nonisolated func subfolderNames(in directoryPath: String) throws -> [String] {
        let directoryURL = expandedDirectoryURL(for: directoryPath)
        let contents = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        return contents
            .filter { isDirectory($0) }
            .map(\.lastPathComponent)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    nonisolated private func expandedDirectoryURL(for path: String) -> URL {
        URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }

    nonisolated private func preparedSSHDirectoryURL(for path: String) throws -> URL {
        let directoryURL = expandedDirectoryURL(for: path)
        var isDirectory: ObjCBool = false

        if fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else {
                throw SSHKeyStoreError.sshDirectoryIsNotDirectory(directoryURL.path)
            }

            return directoryURL
        }

        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        return directoryURL
    }

    nonisolated private func normalizedKeyName(_ name: String) throws -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw SSHKeyStoreError.emptyKeyName
        }

        guard SSHKeyItem.isValidFileName(trimmedName) else {
            throw SSHKeyStoreError.invalidKeyName
        }

        return trimmedName
    }

    nonisolated private func normalizedGeneratedKeyName(_ name: String) throws -> String {
        let normalizedName = try normalizedKeyName(name)
        guard !normalizedName.hasSuffix(".pub") else {
            throw SSHKeyStoreError.invalidKeyName
        }

        return normalizedName
    }

    nonisolated private func normalizedKeyComment(_ comment: String) -> String {
        comment
            .replacing("\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private func targetName(for key: SSHKeyItem, normalizedName: String) -> String {
        if key.kind == .publicKey, !normalizedName.hasSuffix(".pub") {
            return "\(normalizedName).pub"
        }

        return normalizedName
    }

    nonisolated private func targetURLs(
        for key: SSHKeyItem,
        normalizedName: String,
        targetPrimaryURL: URL
    ) -> [URL] {
        switch key.kind {
        case .completePair:
            return [
                targetPrimaryURL,
                targetPrimaryURL.appendingPathExtension("pub")
            ]
        case .privateKey:
            return [targetPrimaryURL]
        case .publicKey:
            return [targetPrimaryURL]
        }
    }

    nonisolated private func validateRenameTargets(sourceURLs: [URL], targetURLs: [URL]) throws {
        guard Set(targetURLs.map(\.path)).count == targetURLs.count else {
            throw SSHKeyStoreError.invalidKeyName
        }

        for (sourceURL, targetURL) in zip(sourceURLs, targetURLs) {
            guard fileManager.fileExists(atPath: sourceURL.path) else {
                throw SSHKeyStoreError.keyFileMissing(sourceURL.path)
            }

            if sourceURL.path != targetURL.path, fileManager.fileExists(atPath: targetURL.path) {
                throw SSHKeyStoreError.keyNameAlreadyExists(targetURL.lastPathComponent)
            }
        }
    }

    nonisolated private func validateDuplicateTargets(sourceURLs: [URL], targetURLs: [URL]) throws {
        guard Set(targetURLs.map(\.path)).count == targetURLs.count else {
            throw SSHKeyStoreError.invalidKeyName
        }

        for (sourceURL, targetURL) in zip(sourceURLs, targetURLs) {
            guard fileManager.fileExists(atPath: sourceURL.path) else {
                throw SSHKeyStoreError.keyFileMissing(sourceURL.path)
            }

            if fileManager.fileExists(atPath: targetURL.path) {
                throw SSHKeyStoreError.keyNameAlreadyExists(targetURL.lastPathComponent)
            }
        }
    }

    nonisolated private func validateGeneratedKeyTargets(privateKeyURL: URL, publicKeyURL: URL) throws {
        if fileManager.fileExists(atPath: privateKeyURL.path) {
            throw SSHKeyStoreError.keyNameAlreadyExists(privateKeyURL.lastPathComponent)
        }

        if fileManager.fileExists(atPath: publicKeyURL.path) {
            throw SSHKeyStoreError.keyNameAlreadyExists(publicKeyURL.lastPathComponent)
        }
    }

    nonisolated private func generatedKeyFilesExist(named name: String, existingFileNames: Set<String>) -> Bool {
        existingFileNames.contains(name) || existingFileNames.contains("\(name).pub")
    }

    nonisolated private func runSSHKeygen(at sshKeygenURL: URL, request: SSHKeyGenerationRequest, privateKeyURL: URL) async throws {
        do {
            let result = try await ProcessRunner.runWithPseudoTerminal(
                executableURL: sshKeygenURL,
                arguments: sshKeygenArguments(for: request, privateKeyURL: privateKeyURL),
                responses: passphraseResponses(for: request.passphrase)
            )

            guard result.terminationStatus == 0 else {
                let message = result.standardError.isEmpty ? result.standardOutput : result.standardError
                throw SSHKeyStoreError.keyGenerationFailed(.output(message))
            }
        } catch let error as SSHKeyStoreError {
            throw error
        } catch {
            throw SSHKeyStoreError.keyGenerationFailed(.underlying(error))
        }
    }

    nonisolated private func runSSHKeygenPassphraseChange(
        privateKeyURL: URL,
        oldPassphrase: String,
        newPassphrase: String
    ) async throws {
        do {
            let sshKeygenURL = try await validatedSSHKeygenURL()
            let result = try await ProcessRunner.runWithPseudoTerminal(
                executableURL: sshKeygenURL,
                arguments: sshKeygenPassphraseArguments(privateKeyURL: privateKeyURL),
                responses: passphraseChangeResponses(
                    oldPassphrase: oldPassphrase,
                    newPassphrase: newPassphrase
                )
            )

            guard result.terminationStatus == 0 else {
                let message = result.standardError.isEmpty ? result.standardOutput : result.standardError
                throw SSHKeyStoreError.passphraseChangeFailed(.output(message))
            }
        } catch let error as SSHKeyStoreError {
            throw error
        } catch {
            throw SSHKeyStoreError.passphraseChangeFailed(.underlying(error))
        }
    }

    nonisolated private func validatedSSHKeygenURL(for type: SSHKeyGenerationType? = nil) async throws -> URL {
        let status = await ExternalToolValidator(fileManager: fileManager).status(
            for: .sshKeygen,
            path: sshKeygenURL.path
        )

        guard status.isAvailable else {
            throw SSHKeyStoreError.sshKeygenUnavailable(status)
        }

        if let type, status.keyTypes?.contains(type) != true {
            throw SSHKeyStoreError.unavailableKeyType
        }
        return URL(filePath: status.path)
    }

    nonisolated private func sshKeygenArguments(
        for request: SSHKeyGenerationRequest,
        privateKeyURL: URL
    ) -> [String] {
        var arguments = [
            "-q",
            "-t", request.keyType.sshKeygenType
        ]

        if let bitCount = request.keyType.bitCount {
            arguments += ["-b", "\(bitCount)"]
        }

        arguments += [
            "-f", privateKeyURL.path,
            "-C", normalizedKeyComment(request.comment)
        ]

        return arguments
    }

    nonisolated private func sshKeygenPassphraseArguments(privateKeyURL: URL) -> [String] {
        [
            "-p",
            "-f", privateKeyURL.path
        ]
    }

    nonisolated private func passphraseResponses(for passphrase: String?) -> [String] {
        let resolvedPassphrase = passphrase ?? ""
        return [resolvedPassphrase, resolvedPassphrase]
    }

    nonisolated private func passphraseChangeResponses(
        oldPassphrase: String,
        newPassphrase: String
    ) -> [String] {
        if oldPassphrase.isEmpty {
            return [newPassphrase, newPassphrase]
        }

        return [oldPassphrase, newPassphrase, newPassphrase]
    }

    nonisolated private func validateGeneratedFiles(_ files: [URL]) throws {
        for file in files {
            let attributes = try fileManager.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  attributes[.referenceCount] as? Int == 1 else {
                throw SSHKeyStoreError.keyGenerationFailed(.expectedRegularFile)
            }
        }
    }

    nonisolated private func removeKeyFiles(at paths: [String]) throws -> Bool {
        // Validate both halves before deleting either. A directory swapped in
        // after the check is still safe because unlink never recurses.
        let existing = try paths.filter { path in
            var isDirectory: ObjCBool = false
            let exists = fileManager.fileExists(atPath: path, isDirectory: &isDirectory)
            guard exists else { return false }
            guard !isDirectory.boolValue else { throw POSIXError(.EISDIR) }
            return true
        }
        for path in existing {
            guard Darwin.unlink(path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
        return !existing.isEmpty
    }

    nonisolated private func isRegularFile(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            return false
        }

        return true
    }

    nonisolated private func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return false
        }

        return isDirectory.boolValue
    }

    nonisolated private func scanKeyFiles(
        in rootURL: URL,
        scanOptions: SSHKeyScanOptions
    ) throws -> [ScannedKeyFile] {
        // The root directory must be readable; its failure propagates to the caller.
        let resolvedRootURL = rootURL.resolvingSymlinksInPath()
        var scannedFiles = try regularFiles(in: resolvedRootURL).map {
            ScannedKeyFile(url: $0, relativeDirectory: "")
        }

        guard scanOptions.includesSubfolders else {
            return scannedFiles
        }

        // Resolving symlinks lets us scan symlinked folders (which otherwise fail
        // directory enumeration) while the visited set guards against symlink cycles.
        var visitedDirectoryPaths: Set<String> = [resolvedRootURL.path]
        for directory in subfolderDirectoriesToScan(
            in: resolvedRootURL,
            scanOptions: scanOptions,
            visitedDirectoryPaths: &visitedDirectoryPaths
        ) {
            let files = (try? regularFiles(in: directory.url)) ?? []
            scannedFiles += files.map {
                ScannedKeyFile(url: $0, relativeDirectory: directory.relativeDirectory)
            }
        }

        return scannedFiles
    }

    nonisolated private func regularFiles(in directoryURL: URL) throws -> [URL] {
        let fileURLs = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        return fileURLs.filter { isRegularFile($0) }
    }

    nonisolated private func subfolderDirectoriesToScan(
        in rootURL: URL,
        scanOptions: SSHKeyScanOptions,
        visitedDirectoryPaths: inout Set<String>
    ) -> [ScanDirectory] {
        switch scanOptions.scope {
        case .allSubfolders:
            return descendantDirectories(
                of: rootURL,
                relativeDirectory: "",
                visitedDirectoryPaths: &visitedDirectoryPaths
            )
        case .selectedFolders:
            var directories: [ScanDirectory] = []
            for relativePath in scanOptions.selectedSubfolders {
                let folderURL = rootURL
                    .appending(path: relativePath, directoryHint: .isDirectory)
                    .resolvingSymlinksInPath()
                guard isDirectory(folderURL), visitedDirectoryPaths.insert(folderURL.path).inserted else {
                    continue
                }

                directories.append(ScanDirectory(url: folderURL, relativeDirectory: relativePath))
                directories += descendantDirectories(
                    of: folderURL,
                    relativeDirectory: relativePath,
                    visitedDirectoryPaths: &visitedDirectoryPaths
                )
            }

            return directories
        }
    }

    nonisolated private func descendantDirectories(
        of directoryURL: URL,
        relativeDirectory: String,
        visitedDirectoryPaths: inout Set<String>
    ) -> [ScanDirectory] {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var directories: [ScanDirectory] = []
        for itemURL in contents where isDirectory(itemURL) {
            let resolvedURL = itemURL.resolvingSymlinksInPath()
            guard visitedDirectoryPaths.insert(resolvedURL.path).inserted else {
                continue
            }

            let childRelativeDirectory = relativeDirectory.isEmpty
                ? itemURL.lastPathComponent
                : "\(relativeDirectory)/\(itemURL.lastPathComponent)"
            directories.append(ScanDirectory(url: resolvedURL, relativeDirectory: childRelativeDirectory))
            directories += descendantDirectories(
                of: resolvedURL,
                relativeDirectory: childRelativeDirectory,
                visitedDirectoryPaths: &visitedDirectoryPaths
            )
        }

        return directories
    }

    nonisolated private func completePairItem(
        privateKeyURL: URL,
        publicKeyURL: URL,
        relativeDirectory: String?
    ) -> SSHKeyItem? {
        guard let privateKey = readPrivateKeyMetadata(at: privateKeyURL) else {
            return nil
        }

        guard let publicKey = readPublicKey(at: publicKeyURL) else {
            return nil
        }

        return SSHKeyItem(
            id: privateKeyURL.path,
            name: privateKeyURL.lastPathComponent,
            publicKeyPath: publicKeyURL.path,
            publicKeyLine: publicKey.line,
            privateKeyPath: privateKeyURL.path,
            filePath: privateKeyURL.path,
            kind: .completePair,
            type: normalizedType(for: publicKey.type),
            fingerprint: publicKey.fingerprint,
            comment: publicKey.comment,
            createdAt: creationDate(for: privateKeyURL),
            isPassphraseProtected: privateKey.isPassphraseProtected,
            relativeDirectory: relativeDirectory
        )
    }

    nonisolated private func standaloneKeyItem(for fileURL: URL, relativeDirectory: String?) -> SSHKeyItem? {
        if fileURL.pathExtension == "pub", let publicKey = readPublicKey(at: fileURL) {
            return SSHKeyItem(
                id: fileURL.path,
                name: fileURL.lastPathComponent,
                publicKeyPath: fileURL.path,
                publicKeyLine: publicKey.line,
                privateKeyPath: nil,
                filePath: fileURL.path,
                kind: .publicKey,
                type: normalizedType(for: publicKey.type),
                fingerprint: publicKey.fingerprint,
                comment: publicKey.comment,
                createdAt: creationDate(for: fileURL),
                isPassphraseProtected: false,
                relativeDirectory: relativeDirectory
            )
        }

        guard let privateKey = readPrivateKeyMetadata(at: fileURL) else {
            return nil
        }

        return SSHKeyItem(
            id: fileURL.path,
            name: fileURL.lastPathComponent,
            publicKeyPath: nil,
            privateKeyPath: fileURL.path,
            filePath: fileURL.path,
            kind: .privateKey,
            type: privateKey.type,
            fingerprint: nil,
            comment: "",
            createdAt: creationDate(for: fileURL),
            isPassphraseProtected: privateKey.isPassphraseProtected,
            relativeDirectory: relativeDirectory
        )
    }

    nonisolated func publicKeyContents(for key: SSHKeyItem) throws -> String {
        guard let path = key.publicKeyPath else {
            throw SSHKeyFileActionError.missingPublicKey
        }

        // A file can be replaced between scanning and copying. Never put
        // unreviewed contents or extra lines from the file on the pasteboard.
        guard let line = key.publicKeyLine,
              readPublicKey(at: URL(filePath: path))?.line == line else {
            throw SSHKeyStoreError.invalidPublicKey
        }
        return line
    }

    nonisolated private func readPublicKey(at url: URL) -> PublicKey? {
        guard
            let contents = try? String(contentsOf: url, encoding: .utf8),
            let line = contents.split(whereSeparator: \.isNewline).first
        else {
            return nil
        }

        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2, isSupportedPublicKeyType(String(parts[0])) else {
            return nil
        }

        guard let keyData = Data(base64Encoded: String(parts[1])) else {
            return nil
        }

        // Keep malformed records manageable, but only expose the line if
        // the SSH blob starts with the advertised algorithm (RFC 4253 §6.6).
        var offset = 0
        let matchesType = readOpenSSHString(from: keyData, offset: &offset) == Data(parts[0].utf8)
        let containsPrivateHeader = line.contains("PRIVATE KEY-----")
        let comment = containsPrivateHeader ? "" : parts.dropFirst(2).joined(separator: " ")
        return PublicKey(
            type: String(parts[0]),
            line: matchesType && !containsPrivateHeader ? String(line) : nil,
            comment: comment,
            fingerprint: Self.fingerprint(forPublicKeyData: keyData)
        )
    }

    nonisolated private func readPrivateKeyMetadata(at url: URL) -> PrivateKeyMetadata? {
        guard
            let contents = try? String(contentsOf: url, encoding: .utf8),
            !contents.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return nil
        }

        let type: String
        if contents.contains("-----BEGIN OPENSSH PRIVATE KEY-----") {
            type = "OPENSSH PRIVATE KEY"
        } else if contents.contains("-----BEGIN RSA PRIVATE KEY-----") {
            type = "RSA PRIVATE KEY"
        } else if contents.contains("-----BEGIN EC PRIVATE KEY-----") {
            type = "EC PRIVATE KEY"
        } else if contents.contains("-----BEGIN DSA PRIVATE KEY-----") {
            type = "DSA PRIVATE KEY"
        } else if contents.contains("-----BEGIN PRIVATE KEY-----") {
            type = "PRIVATE KEY"
        } else {
            return nil
        }

        return PrivateKeyMetadata(
            type: type,
            isPassphraseProtected: isPassphraseProtectedPrivateKey(contents: contents)
        )
    }

    nonisolated private func isPassphraseProtectedPrivateKey(contents: String) -> Bool {
        if contents.contains("-----BEGIN ENCRYPTED PRIVATE KEY-----")
            || contents.contains("Proc-Type: 4,ENCRYPTED")
            || contents.contains("DEK-Info:") {
            return true
        }

        guard contents.contains("-----BEGIN OPENSSH PRIVATE KEY-----") else {
            return false
        }

        return openSSHPrivateKeyCipherName(in: contents).map { $0 != "none" } ?? false
    }

    nonisolated private func openSSHPrivateKeyCipherName(in contents: String) -> String? {
        let base64Body = contents
            .split(whereSeparator: \.isNewline)
            .filter { !$0.hasPrefix("-----") }
            .joined()

        guard let data = Data(base64Encoded: base64Body) else {
            return nil
        }

        let authMagic = Data("openssh-key-v1\0".utf8)
        guard data.starts(with: authMagic) else {
            return nil
        }

        var offset = authMagic.count
        return readOpenSSHString(from: data, offset: &offset).flatMap {
            String(data: $0, encoding: .utf8)
        }
    }

    nonisolated static func fingerprint(forPublicKeyData data: Data) -> String {
        let digest = SHA256.hash(data: data)
        let base64Digest = Data(digest).base64EncodedString().trimmingCharacters(in: CharacterSet(charactersIn: "="))
        return "SHA256:\(base64Digest)"
    }

    nonisolated private func readOpenSSHString(from data: Data, offset: inout Int) -> Data? {
        guard offset + 4 <= data.count else {
            return nil
        }

        let length = data[offset..<offset + 4].reduce(0) { partialResult, byte in
            (partialResult << 8) | Int(byte)
        }
        offset += 4

        guard offset + length <= data.count else {
            return nil
        }

        defer {
            offset += length
        }
        return data[offset..<offset + length]
    }

    nonisolated private func isSupportedPublicKeyType(_ type: String) -> Bool {
        type == "ssh-ed25519"
            || type == "ssh-rsa"
            || type == "ssh-mldsa44-ed25519"
            || type == "ssh-mldsa87-p384"
            || type.hasPrefix("ecdsa-")
            || type.hasPrefix("sk-")
    }

    nonisolated private func normalizedType(for type: String) -> String {
        switch type {
        case "ssh-ed25519":
            return "ED25519"
        case "ssh-mldsa44-ed25519":
            return SSHKeyGenerationType.mldsa44.title
        case "ssh-mldsa87-p384":
            return SSHKeyGenerationType.mldsa87.title
        case "ssh-rsa":
            return "RSA"
        case let value where value.hasPrefix("ecdsa-"):
            return "ECDSA"
        case let value where value.hasPrefix("sk-ssh-ed25519"):
            return "sk-ssh-ed25519"
        case let value where value.hasPrefix("sk-ecdsa"):
            return "sk-ecdsa"
        default:
            return type
        }
    }

    nonisolated private func creationDate(for privateKeyURL: URL) -> Date {
        do {
            let values = try privateKeyURL.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            return values.creationDate ?? values.contentModificationDate ?? .now
        } catch {
            return .now
        }
    }
}

private extension SSHKeyItem {
    nonisolated var pathsToDelete: [String] {
        switch kind {
        case .completePair:
            return [privateKeyPath, publicKeyPath].compactMap(\.self)
        case .privateKey, .publicKey:
            return [filePath]
        }
    }

    nonisolated var pathsToRename: [String] {
        switch kind {
        case .completePair:
            return [privateKeyPath, publicKeyPath].compactMap(\.self)
        case .privateKey, .publicKey:
            return [filePath]
        }
    }
}
