import Foundation

@MainActor
extension AppModel {
    enum PathSelectionError: Error {
        case unreadableDirectory
        case invalidSSHKeygen(ExternalToolStatus)

        func message(using localization: L10n = .shared) -> String {
            switch self {
            case .unreadableDirectory:
                return localization.resolve("Couldn’t open the SSH directory. Choose a readable folder.")
            case .invalidSSHKeygen(let status):
                let warning = status.warningMessage(using: localization)
                    ?? localization.resolve("Choose a valid ssh-keygen executable.")
                return localization.resolve("Path unchanged. \(warning)")
            }
        }
    }

    @discardableResult
    func changeSSHDirectory(to selectedPath: String) async -> PathSelectionError? {
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(selectedPath)
        guard normalizedPath != sshDirectoryPath else {
            return nil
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
            return nil
        } catch {
            return .unreadableDirectory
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
                    configErrorDescription = { L10n.text("Unable to create SSH config: \(error.localizedDescription)") }
                }
            }
        } catch {
            return
        }
    }

    @discardableResult
    func setSSHKeygenPath(_ path: String) async -> PathSelectionError? {
        let normalizedPath = ExternalToolPath.normalizeExecutablePath(
            path,
            defaultPath: ExternalTool.sshKeygen.defaultPath
        )
        let selection = UUID()
        pendingSSHKeygenSelection = (selection, normalizedPath)
        defer {
            if pendingSSHKeygenSelection?.id == selection {
                pendingSSHKeygenSelection = nil
            }
        }
        let status = await externalToolValidator.status(for: .sshKeygen, path: normalizedPath)

        guard pendingSSHKeygenSelection?.id == selection else { return nil }
        guard status.isAvailable else {
            return .invalidSSHKeygen(status)
        }

        applyValidatedSSHKeygenStatus(status)
        preferences.setSSHKeygenPath(normalizedPath)
        await keyStorage.updateSSHKeygenPath(normalizedPath)
        return nil
    }

    @discardableResult
    func resetSSHKeygenPath() async -> PathSelectionError? {
        await setSSHKeygenPath(ExternalTool.sshKeygen.defaultPath)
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
        keyErrorDescription = nil
        configErrorDescription = nil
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
