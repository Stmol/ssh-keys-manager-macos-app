import Foundation

@MainActor
extension AppModel {
    var clipboardClearSeconds: Int {
        get {
            preferences.clipboardClearSeconds
        }
        set {
            preferences.setClipboardClearSeconds(newValue)
        }
    }

    var confirmPrivateKeyCopy: Bool {
        get {
            preferences.confirmPrivateKeyCopy && !isPrivateKeyCopyConfirmationSuppressed
        }
        set {
            preferences.setConfirmPrivateKeyCopy(newValue)
            isPrivateKeyCopyConfirmationSuppressed = false
        }
    }

    func loadKeys() {
        Task {
            await loadKeysAsync()
        }
    }

    func loadKeysIfNeeded() async {
        guard loadedKeysDirectoryPath != sshDirectoryPath else {
            return
        }

        await loadKeysAsync()
    }

    func revealSSHDirectoryInFinder() {
        guard isSSHDirectoryRevealable else {
            return
        }

        keyActions.openDirectory(atPath: sshDirectoryPath)
    }

    /// A context click can target a row other than the selection. Capture
    /// that row in the sheet and show its details while the sheet is open.
    func presentKeyDetailSheet(_ sheet: SSHKeyDetailSheet) {
        guard !hasActiveSheet else { return }
        selectedKeyID = sheet.key.id
        activeKeyDetailSheet = sheet
    }

    func revealSelectedKeyInFinder() {
        guard let selectedKey else {
            return
        }

        revealKeyInFinder(selectedKey)
    }

    func revealKeyInFinder(_ key: SSHKeyItem) {
        keyActions.reveal(key)
    }

    func copySelectedPublicKey() async {
        guard let selectedKey else {
            return
        }

        await copyPublicKey(for: selectedKey)
    }

    func copySelectedPrivateKey() async {
        guard let selectedKey else {
            return
        }

        await copyPrivateKey(for: selectedKey)
    }

    func copyPublicKey(for key: SSHKeyItem) async {
        notification = await publicKeyCopyResult(for: key)
    }

    func copyPrivateKey(for key: SSHKeyItem) async {
        if let result = await privateKeyCopyResult(for: key, includeClearDelay: true) {
            notification = result
        }
    }

    // The window and the status menu present the same result on their own surface.
    func publicKeyCopyResult(for key: SSHKeyItem) async -> AppNotification {
        do {
            let contents = try await keyStorage.publicKeyContents(for: key)
            return copyToClipboard(contents, successMessage: "Public key was copied to the clipboard")
        } catch {
            return AppNotification(localizedMessage: "Couldn’t copy the public key. Refresh Keys and try again.", kind: .danger)
        }
    }

    func privateKeyCopyResult(for key: SSHKeyItem, includeClearDelay: Bool = false) async -> AppNotification? {
        guard shouldCopyPrivateKey(named: key.displayName) else {
            return nil
        }

        do {
            let contents = try await keyStorage.privateKeyContents(for: key)
            let clearSeconds = clipboardClearSeconds
            guard keyActions.copySensitiveToPasteboard(
                contents,
                clearAfter: TimeInterval(clearSeconds)
            ) else {
                return AppNotification(localizedMessage: "Couldn’t copy the private key to the clipboard. Try again.", kind: .danger)
            }
            // The status menu may reopen long after the clipboard has cleared.
            let message: LocalizedStringResource = includeClearDelay
                ? privateKeyCopyNotification(clearSeconds: clearSeconds)
                : "Private key was copied to the clipboard"
            return AppNotification(localizedMessage: message, kind: .success)
        } catch {
            return AppNotification(localizedMessage: "Couldn’t read the private key. Check the file and its permissions.", kind: .danger)
        }
    }

    func copyDetailValue(_ value: String?) {
        guard let value, !value.isEmpty else { return }
        notification = copyToClipboard(value, successMessage: "Copied to clipboard")
    }

    private func copyToClipboard(_ contents: String, successMessage: LocalizedStringResource) -> AppNotification {
        if keyActions.copyToPasteboard(contents) {
            return AppNotification(localizedMessage: successMessage, kind: .success)
        } else {
            return AppNotification(localizedMessage: "Couldn’t copy to the clipboard. Try again.", kind: .danger)
        }
    }

    func deleteSelectedKey() async throws {
        guard let selectedKey else {
            return
        }

        try await deleteKey(selectedKey)
    }

    /// Acts on the CAPTURED key (owner round 8 F1): sheet actions resolve
    /// their target from the sheet's payload, never from the live
    /// selection, so a mid-sheet filter change cannot retarget or swallow
    /// the operation.
    func deleteKey(_ key: SSHKeyItem) async throws {
        let previousIndex = displayedKeys.firstIndex { $0.id == key.id } ?? 0
        let runner = WorkspaceMutationRunner(model: self)

        try await runner.runKeyMutation { directoryPath in
            do {
                try await keyStorage.delete(key)
                guard runner.isCurrentWorkspace(directoryPath) else {
                    return
                }

                showNotification("Deleted \(key.name)", kind: .success)
                try await reloadKeyInventory(from: directoryPath)
                guard runner.isCurrentWorkspace(directoryPath) else {
                    return
                }

                runner.selectNextVisibleKey(afterDeletingAt: previousIndex)
            } catch {
                keyErrorDescription = { [name = key.name] in
                    L10n.text("Unable to delete \(name): \(error.localizedDescription)")
                }
                throw error
            }
        }
    }

    func updateSelectedKeyComment(_ comment: String) async throws {
        guard let selectedKey else {
            return
        }

        try await updateKeyComment(selectedKey, comment: comment)
    }

    /// Acts on the CAPTURED key (owner round 8 F1) — see `deleteKey`.
    func updateKeyComment(_ key: SSHKeyItem, comment: String) async throws {
        let runner = WorkspaceMutationRunner(model: self)

        try await runner.runKeyMutation { directoryPath in
            do {
                try await keyStorage.updateComment(for: key, comment: comment)
                try await reloadKeyInventoryPreservingSelection(
                    key.id,
                    directoryPath: directoryPath,
                    failurePrefix: "Updated comment, but could not refresh SSH keys"
                )
            } catch {
                keyErrorDescription = { [name = key.name] in
                    L10n.text("Unable to update comment for \(name): \(error.localizedDescription)")
                }
                throw error
            }
        }
    }

    func changeSelectedKeyPassphrase(oldPassphrase: String, newPassphrase: String) async throws {
        guard let selectedKey else {
            return
        }

        try await changeKeyPassphrase(
            selectedKey,
            oldPassphrase: oldPassphrase,
            newPassphrase: newPassphrase
        )
    }

    /// Acts on the CAPTURED key (owner round 8 F1) — see `deleteKey`.
    func changeKeyPassphrase(
        _ key: SSHKeyItem,
        oldPassphrase: String,
        newPassphrase: String
    ) async throws {
        let isChangingExistingPassphrase = key.isPassphraseProtected
        let runner = WorkspaceMutationRunner(model: self)

        try await runner.runKeyMutation { directoryPath in
            do {
                try await keyStorage.changePassphrase(
                    for: key,
                    oldPassphrase: oldPassphrase,
                    newPassphrase: newPassphrase
                )
                guard runner.isCurrentWorkspace(directoryPath) else {
                    return
                }
            } catch {
                let message: LocalizedStringResource = isChangingExistingPassphrase
                    ? "Unable to change passphrase for \(key.name)"
                    : "Unable to add passphrase for \(key.name)"
                showNotification(message, kind: .danger)
                throw error
            }

            do {
                try await reloadKeyInventory(from: directoryPath)
                guard runner.isCurrentWorkspace(directoryPath) else {
                    return
                }

                runner.restoreSelectedKey(key.id)
                let message: LocalizedStringResource = isChangingExistingPassphrase
                    ? "Changed passphrase for \(key.name)"
                    : "Added passphrase for \(key.name)"
                showNotification(message, kind: .success)
            } catch {
                keyErrorDescription = {
                    isChangingExistingPassphrase
                        ? L10n.text("Changed passphrase, but could not refresh SSH keys: \(error.localizedDescription)")
                        : L10n.text("Added passphrase, but could not refresh SSH keys: \(error.localizedDescription)")
                }
                throw error
            }
        }
    }

    func renameSelectedKey(to newName: String) async throws {
        guard let selectedKey else {
            return
        }

        try await renameKey(selectedKey, to: newName)
    }

    /// Acts on the CAPTURED key (owner round 8 F1) — see `deleteKey`.
    func renameKey(_ key: SSHKeyItem, to newName: String) async throws {
        let runner = WorkspaceMutationRunner(model: self)

        try await runner.runKeyMutation { directoryPath in
            let renameResult: SSHKeyRenameResult

            do {
                renameResult = try await keyStorage.rename(key, to: newName)
            } catch {
                keyErrorDescription = { [name = key.name] in
                    L10n.text("Unable to rename \(name): \(error.localizedDescription)")
                }
                throw error
            }

            do {
                try await configStorage.renameIdentityFileReferences(
                    renameResult.pathReplacements,
                    inDirectory: directoryPath,
                    propertyIndentation: hostPropertyIndentation,
                    backupLimit: configBackupLimit
                )
            } catch let renameConfigError {
                do {
                    try await rollbackRenamedKey(key, renameResult: renameResult)
                } catch let rollbackFailure {
                    let rollbackError = KeyRenameRecoveryError(
                        renameError: renameConfigError,
                        rollbackError: rollbackFailure
                    )
                    keyErrorDescription = { [name = key.name] in
                        L10n.text("Unable to rename \(name): \(rollbackError.localizedDescription)")
                    }
                    throw rollbackError
                }

                keyErrorDescription = { [name = key.name] in
                    L10n.text("Unable to rename \(name): \(renameConfigError.localizedDescription)")
                }
                throw renameConfigError
            }

            await refreshLoadedConfigAfterKeyRename(in: directoryPath)
            try await reloadKeyInventoryPreservingSelection(
                renameResult.keyID,
                directoryPath: directoryPath,
                failurePrefix: "Renamed key, but could not refresh SSH keys"
            )
        }
    }

    func duplicateSelectedKey(to newName: String) async throws {
        guard let selectedKey else {
            return
        }

        try await duplicateKey(selectedKey, to: newName)
    }

    /// Acts on the CAPTURED key (owner round 8 F1) — see `deleteKey`.
    func duplicateKey(_ key: SSHKeyItem, to newName: String) async throws {
        try await WorkspaceMutationRunner(model: self).runKeyMutation(requiresWriteAccess: false) { directoryPath in
            do {
                let duplicatedKeyID = try await keyStorage.duplicate(key, to: newName)
                try await reloadKeyInventoryPreservingSelection(
                    duplicatedKeyID,
                    directoryPath: directoryPath,
                    failurePrefix: "Duplicated key, but could not refresh SSH keys"
                )
            } catch {
                keyErrorDescription = { [name = key.name] in
                    L10n.text("Unable to duplicate \(name): \(error.localizedDescription)")
                }
                throw error
            }
        }
    }

    func availableKeyName(for baseName: String) async -> String? {
        try? await keyStorage.availableKeyName(for: baseName, in: sshDirectoryPath)
    }

    func generateKey(_ request: SSHKeyGenerationRequest) async throws {
        let runner = WorkspaceMutationRunner(model: self)

        try await runner.runKeyMutation { directoryPath in
            do {
                guard !isCheckingSSHKeygen, sshKeygenStatus.keyTypes?.contains(request.keyType) == true else {
                    throw SSHKeyStoreError.unavailableKeyType
                }
                let generatedKeyID = try await keyStorage.generateKey(request, in: directoryPath) {
                    try runner.guardWriteAccessIfNeeded()
                    guard runner.isCurrentWorkspace(directoryPath) else { throw CancellationError() }
                }
                guard runner.isCurrentWorkspace(directoryPath) else {
                    return
                }

                try await reloadKeyInventory(from: directoryPath)
                guard runner.isCurrentWorkspace(directoryPath) else {
                    return
                }

                runner.restoreSelectedKey(generatedKeyID)
                showNotification("Generated \(request.fileName)", kind: .success)
            } catch {
                if let failure = error as? SSHKeyStoreError, !isCheckingSSHKeygen {
                    switch failure {
                    case .unavailableKeyType, .sshKeygenUnavailable:
                        refreshSSHKeygenStatus()
                    default:
                        break
                    }
                }
                keyErrorDescription = { error.localizedDescription }
                throw error
            }
        }
    }
}

private extension AppModel {
    func loadKeysAsync() async {
        let previousSelection = selectedKeyID
        let directoryPath = sshDirectoryPath
        var didLoadKeys = false

        await withKeyOperation {
            do {
                let validatedPath = try validateWorkspaceDirectory(at: directoryPath)
                guard validatedPath == sshDirectoryPath else {
                    return
                }

                try await reloadKeyInventory(from: directoryPath)

                if let previousSelection, displayedKeys.contains(where: { $0.id == previousSelection }) {
                    selectedKeyID = previousSelection
                } else {
                    selectedKeyID = displayedKeys.first?.id
                }

                didLoadKeys = true
            } catch {
                guard directoryPath == sshDirectoryPath else {
                    return
                }

                keys = []
                otherKeys = []
                selectedKeyID = nil
                keyErrorDescription = { L10n.text("Unable to load SSH keys: \(error.localizedDescription)") }
            }

            if directoryPath == sshDirectoryPath {
                recomputeSSHDirectoryRevealability()
            }

            if didLoadKeys, directoryPath == sshDirectoryPath {
                loadedKeysDirectoryPath = directoryPath
            }
        }
    }

    func shouldCopyPrivateKey(named keyName: String) -> Bool {
        guard confirmPrivateKeyCopy else {
            return true
        }

        guard privateKeyCopyConfirmer.confirmCopy(keyName: keyName) else {
            return false
        }

        if privateKeyCopyConfirmer.suppressConfirmationUntilAppRestarts {
            isPrivateKeyCopyConfirmationSuppressed = true
        }

        return true
    }

    func privateKeyCopyNotification(clearSeconds: Int) -> LocalizedStringResource {
        guard clearSeconds > 0 else {
            return "Private key was copied to the clipboard"
        }

        return "Private key copied - clearing in \(clearSeconds)s"
    }

    func rollbackRenamedKey(_ originalKey: SSHKeyItem, renameResult: SSHKeyRenameResult) async throws {
        guard !renameResult.pathReplacements.isEmpty else {
            return
        }

        let renamedKey = originalKey.applyingRenameResult(renameResult)
        _ = try await keyStorage.rename(renamedKey, to: originalKey.name)
    }
}

private extension SSHKeyItem {
    func applyingRenameResult(_ renameResult: SSHKeyRenameResult) -> SSHKeyItem {
        SSHKeyItem(
            id: renameResult.keyID,
            name: URL(filePath: renameResult.keyID).lastPathComponent,
            publicKeyPath: publicKeyPath.map { renameResult.pathReplacements[$0] ?? $0 },
            privateKeyPath: privateKeyPath.map { renameResult.pathReplacements[$0] ?? $0 },
            filePath: renameResult.pathReplacements[filePath] ?? renameResult.keyID,
            kind: kind,
            type: type,
            fingerprint: fingerprint,
            comment: comment,
            createdAt: createdAt,
            isPassphraseProtected: isPassphraseProtected,
            relativeDirectory: relativeDirectory
        )
    }
}

private struct KeyRenameRecoveryError: LocalizedError {
    let renameError: Error
    let rollbackError: Error

    var errorDescription: String? {
        L10n.text("Failed to update SSH config after renaming the key, and rollback failed: \(renameError.localizedDescription). Rollback error: \(rollbackError.localizedDescription)")
    }
}
