import Foundation

@MainActor
extension AppModel {
    func changeSSHDirectory(to selectedPath: String) async {
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(selectedPath)
        guard normalizedPath != sshDirectoryPath else {
            return
        }

        beginDirectoryChange()
        defer {
            endDirectoryChange()
        }

        do {
            let validatedPath = try validateWorkspaceDirectory(at: normalizedPath)
            resetWorkspaceState(for: validatedPath)
            preferences.setSSHDirectoryPath(validatedPath)

            async let keysReload: Void = loadKeysIfNeeded()
            async let configReload: Void = loadConfigIfNeeded()
            async let subfoldersReload: Void = refreshAvailableSubfolders()
            _ = await (keysReload, configReload, subfoldersReload)
        } catch {
            showNotification(error.localizedDescription, kind: .danger)
        }
    }

    func refreshAvailableSubfolders() async {
        let directoryPath = sshDirectoryPath

        do {
            let subfolders = try await keyStorage.subfolderNames(in: directoryPath)
            guard directoryPath == sshDirectoryPath else {
                return
            }

            availableSubfolders = subfolders
        } catch {
            guard directoryPath == sshDirectoryPath else {
                return
            }

            availableSubfolders = []
        }
    }

    func setSelectedSubfolders(_ folders: [String]) {
        guard folders != selectedSubfolders else {
            return
        }

        selectedSubfolders = folders
    }

    /// Creates the missing SSH config file — a brand-NEW file, so it stays
    /// allowed in read-only mode (the model rule: read-only blocks mutations
    /// of EXISTING files; creating new ones — like generating a key — does
    /// not). The UI CTA is not read-only-gated for the same reason, and this
    /// write-access flag used to disagree: with read-only ON the button was
    /// enabled but the mutation threw "Operation is unavailable" (live
    /// audit, PR #17 review round 6).
    func createEmptyConfigFile() async {
        let runner = WorkspaceMutationRunner(model: self)

        do {
            try await runner.runConfigMutation(requiresWriteAccess: false) { directoryPath in
                do {
                    _ = try validateWorkspaceDirectory(at: directoryPath)
                    try await configStorage.createEmptyConfig(inDirectory: directoryPath)
                    guard runner.isCurrentWorkspace(directoryPath) else {
                        return
                    }

                    try await reloadConfigEntries(from: directoryPath)
                    guard runner.isCurrentWorkspace(directoryPath) else {
                        return
                    }

                    selectedConfigEntryID = configEntries.first?.id
                    showNotification("Created SSH config file", kind: .success)
                } catch {
                    guard runner.isCurrentWorkspace(directoryPath) else {
                        return
                    }

                    configEntries = []
                    originalConfigEntries = []
                    selectedConfigEntryID = nil
                    isConfigFileMissing = true
                    configErrorMessage = "Unable to create SSH config: \(error.localizedDescription)"
                }
            }
        } catch {
            return
        }
    }

    func setSSHKeygenPath(_ path: String) async {
        let normalizedPath = ExternalToolPath.normalizeExecutablePath(
            path,
            defaultPath: ExternalTool.sshKeygen.defaultPath
        )
        let status = await externalToolValidator.status(for: .sshKeygen, path: normalizedPath)

        guard status.isAvailable else {
            showNotification("Wrong binary selected", kind: .danger)
            return
        }

        sshKeygenPath = normalizedPath
        preferences.setSSHKeygenPath(normalizedPath)
        sshKeygenStatus = status
        await keyStorage.updateSSHKeygenPath(normalizedPath)

        if sshKeygenStatus.isAvailable {
            showNotification("Updated ssh-keygen path", kind: .success)
        } else if let warningMessage = sshKeygenStatus.warningMessage {
            showNotification(warningMessage, kind: .warning)
        }
    }

    func resetSSHKeygenPath() async {
        await setSSHKeygenPath(ExternalTool.sshKeygen.defaultPath)
    }

    /// Refreshes the full (probed) ssh-keygen status off the main thread.
    /// The probe launches ssh-keygen twice, so it must never run
    /// synchronously on MainActor.
    func refreshSSHKeygenStatus() {
        let validator = externalToolValidator
        let path = sshKeygenPath

        Task {
            sshKeygenStatus = await validator.status(for: .sshKeygen, path: path)
        }
    }
}

private extension AppModel {
    func resetWorkspaceState(for directoryPath: String) {
        invalidateConfigHostReachability()
        sshDirectoryPath = directoryPath
        recomputeSSHDirectoryRevealability()
        keys = []
        otherKeys = []
        configEntries = []
        originalConfigEntries = []
        selectedKeyID = nil
        selectedConfigEntryID = nil
        loadedKeysDirectoryPath = nil
        loadedConfigDirectoryPath = nil
        keyErrorMessage = nil
        configErrorMessage = nil
        isConfigFileMissing = false
        // The sheets die with the workspace that spawned them (round 9
        // G2): a captured-key sheet from the OLD workspace would act on
        // paths invisible in the new one — its captured item's files are
        // not part of this workspace, and rename would even rewrite the
        // NEW workspace's config IdentityFile references.
        activeKeySheet = nil
        activeKeyDetailSheet = nil
        activeConfigSheet = nil
    }

    func beginDirectoryChange() {
        activeDirectoryChangeCount += 1
        isChangingSSHDirectory = true
    }

    func endDirectoryChange() {
        activeDirectoryChangeCount = max(activeDirectoryChangeCount - 1, 0)
        isChangingSSHDirectory = activeDirectoryChangeCount > 0
    }
}
