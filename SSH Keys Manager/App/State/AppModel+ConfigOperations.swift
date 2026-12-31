import Foundation

@MainActor
extension AppModel {
    func loadConfig() {
        Task {
            await loadConfigAsync()
        }
    }

    func loadConfigIfNeeded() async {
        guard loadedConfigDirectoryPath != sshDirectoryPath else {
            return
        }

        await loadConfigAsync()
    }

    func revealConfigInFinder() {
        guard isSSHDirectoryRevealable else {
            return
        }

        let configPath = SSHWorkspacePath.configFilePath(for: sshDirectoryPath)
        if FileManager.default.fileExists(atPath: configPath) {
            keyActions.reveal(fileAtPath: configPath)
        } else {
            keyActions.openDirectory(atPath: sshDirectoryPath)
        }
    }

    func addConfigHost(_ request: SSHConfigHostSaveRequest) async throws {
        try await saveConfigHost(request, replacing: nil)
    }

    func updateConfigHost(_ entry: SSHConfigEntry, with request: SSHConfigHostSaveRequest) async throws {
        try await saveConfigHost(request, replacing: entry)
    }

    func loadAgentIdentityFileOptions() async -> [SSHConfigIdentityFileOption] {
        let directoryPath = sshDirectoryPath
        return await agentKeyProvider.loadKeys().map { key in
            SSHConfigIdentityFileOption(
                keyName: key.name,
                value: OnePasswordAgent.identityFilePath(for: key, inDirectory: directoryPath),
                agentKey: key
            )
        }
    }

    private func saveConfigHost(_ request: SSHConfigHostSaveRequest, replacing entry: SSHConfigEntry?) async throws {
        let runner = WorkspaceMutationRunner(model: self)
        let mutation = entry.map { SSHConfigMutation.update(entry: $0, request: request) } ?? .add(request)
        let message: LocalizedStringResource = entry == nil
            ? "Added SSH config host \(request.trimmedHost)"
            : "Updated SSH config host \(request.trimmedHost)"

        try await runner.runConfigMutation { directoryPath in
            // Existing hosts without new keys only need the check inside configStorage.apply.
            if !request.agentKeys.isEmpty || (entry == nil && mutation.needsAgentCheck) {
                try await configStorage.checkAgentSettings(mutation, inDirectory: directoryPath)
                try Task.checkCancellation()
                try runner.guardWriteAccess()
            }
            let savedKeys: SSHSavedAgentKeys
            do {
                savedKeys = try await agentKeyProvider.savePublicKeys(request.agentKeys, inDirectory: directoryPath)
                do {
                    try runner.guardWriteAccess()
                    try await configStorage.apply(
                        mutation,
                        inDirectory: directoryPath,
                        propertyIndentation: hostPropertyIndentation,
                        backupLimit: configBackupLimit
                    )
                } catch {
                    await agentKeyProvider.removePublicKeys(savedKeys)
                    throw error
                }
            } catch SSHConfigWriterError.hostBlockNotFound {
                throw SSHConfigWriterError.hostBlockNotFound
            } catch let error as ReadOnlyModeRestrictionError {
                throw error
            } catch let warnings as SSHConfigAgentWarnings {
                throw warnings
            } catch {
                if runner.isCurrentWorkspace(directoryPath) {
                    configErrorDescription = { [isNew = entry == nil] in
                        isNew
                            ? L10n.text("Unable to add SSH config host: \(error.localizedDescription)")
                            : L10n.text("Unable to update SSH config host: \(error.localizedDescription)")
                    }
                }
                throw error
            }

            guard await reloadCommittedConfig(in: directoryPath, operation: message) else { return }
            runner.restoreSelectedConfigEntry(
                host: request.trimmedHost,
                fallbackID: entry?.id,
                preferLastHostMatch: entry == nil
            )
            showNotification(message, kind: .success)

            // Use the normal refresh path for selection and load errors.
            if !savedKeys.files.isEmpty, includeSubfolders, loadedKeysDirectoryPath == directoryPath {
                loadedKeysDirectoryPath = nil
                await loadKeysIfNeeded()
            }
        }
    }

    func deleteConfigHost(_ entry: SSHConfigEntry) async throws {
        let runner = WorkspaceMutationRunner(model: self)

        try await runner.runConfigMutation(resetError: false, resetMissingFlag: false) { directoryPath in
            guard let previousIndex = configEntries.firstIndex(of: entry) else {
                throw SSHConfigWriterError.hostBlockNotFound
            }

            try await configStorage.apply(
                .delete(entry: entry),
                inDirectory: directoryPath,
                propertyIndentation: hostPropertyIndentation,
                backupLimit: configBackupLimit
            )
            let message: LocalizedStringResource = "Deleted SSH config host \(entry.host)"
            guard await reloadCommittedConfig(in: directoryPath, operation: message) else { return }
            runner.selectNextConfigEntry(afterDeletingAt: previousIndex)
            showNotification(message, kind: .success)
        }
    }

    func refreshLoadedConfigAfterKeyRename(in directoryPath: String) async {
        guard directoryPath == sshDirectoryPath,
              loadedConfigDirectoryPath == directoryPath || !configEntries.isEmpty else { return }

        // Rewriting one IdentityFile changes the document fingerprint of every host.
        await withConfigOperation {
            guard await reloadCommittedConfig(in: directoryPath, operation: "Renamed SSH key") else { return }
            if !configEntries.contains(where: { $0.id == selectedConfigEntryID }) {
                selectedConfigEntryID = configEntries.first?.id
            }
        }
    }

    private func reloadCommittedConfig(in directoryPath: String, operation: LocalizedStringResource) async -> Bool {
        guard directoryPath == sshDirectoryPath else { return false }
        do {
            try await reloadConfigEntries(from: directoryPath)
        } catch {
            guard directoryPath == sshDirectoryPath else { return false }
            clearConfigAfterFailedReload(operation)
            return false
        }
        guard directoryPath == sshDirectoryPath else { return false }
        invalidateConfigHostReachability()
        return true
    }

    // The change is committed. Do not let the sheet retry it against stale entries.
    private func clearConfigAfterFailedReload(_ operation: LocalizedStringResource) {
        invalidateConfigHostReachability()
        configEntries = []
        originalConfigEntries = []
        selectedConfigEntryID = nil
        loadedConfigDirectoryPath = nil
        let warning = AppNotification(configReloadFailureAfter: operation)
        configErrorDescription = { warning.message }
        notification = warning
    }

    func checkConfigHostReachability() {
        let directoryPath = sshDirectoryPath
        let entries = configEntries
        let retainedModel = self
        let preparedEntries = entries.map { entry in
            (entry, SSHHostReachabilityResolver.resolveTarget(for: entry))
        }

        configHostReachabilityTask?.cancel()
        configHostCheckGeneration += 1
        let generation = configHostCheckGeneration

        var statuses: [SSHConfigEntry.ID: SSHConfigHostReachabilityStatus] = [:]
        var initialErrorCount = 0
        var readyEntries: [(SSHConfigEntry, SSHHostReachabilityTarget)] = []

        for (entry, resolution) in preparedEntries {
            switch resolution {
            case .unsupported:
                break
            case .invalidConfiguration:
                statuses[entry.id] = .error
                initialErrorCount += 1
            case .target(let target):
                statuses[entry.id] = .checking
                readyEntries.append((entry, target))
            }
        }

        configHostStatuses = statuses
        isCheckingConfigHosts = !readyEntries.isEmpty

        guard !readyEntries.isEmpty else {
            if initialErrorCount > 0 {
                showConfigReachabilityErrorSummary(count: initialErrorCount)
            }
            return
        }

        configHostReachabilityTask = Task {
            await runReachabilityChecks(
                model: retainedModel,
                entries: readyEntries,
                directoryPath: directoryPath,
                generation: generation,
                initialErrorCount: initialErrorCount
            )
        }
    }
}

private extension AppModel {
    func loadConfigAsync() async {
        let previousSelection = selectedConfigEntryID
        let directoryPath = sshDirectoryPath
        var didLoadConfig = false
        invalidateConfigHostReachability()

        await withConfigOperation {
            do {
                let validatedPath = try validateWorkspaceDirectory(at: directoryPath)
                guard validatedPath == sshDirectoryPath else {
                    return
                }

                try await reloadConfigEntries(from: directoryPath)

                if let previousSelection, configEntries.contains(where: { $0.id == previousSelection }) {
                    selectedConfigEntryID = previousSelection
                } else {
                    selectedConfigEntryID = configEntries.first?.id
                }

                didLoadConfig = true
            } catch SSHConfigLoadError.fileMissing {
                guard directoryPath == sshDirectoryPath else {
                    return
                }

                configEntries = []
                originalConfigEntries = []
                selectedConfigEntryID = nil
                isConfigFileMissing = true
            } catch {
                guard directoryPath == sshDirectoryPath else {
                    return
                }

                configEntries = []
                originalConfigEntries = []
                selectedConfigEntryID = nil
                configErrorDescription = { L10n.text("Unable to load SSH config: \(error.localizedDescription)") }
            }

            if directoryPath == sshDirectoryPath {
                recomputeSSHDirectoryRevealability()
            }

            if didLoadConfig, directoryPath == sshDirectoryPath {
                loadedConfigDirectoryPath = directoryPath
            }
        }

        guard didLoadConfig, directoryPath == sshDirectoryPath else {
            return
        }

        scheduleAutoConfigReachabilityCheckIfNeeded()
    }

    func scheduleAutoConfigReachabilityCheckIfNeeded() {
        guard !configEntries.isEmpty else {
            return
        }

        checkConfigHostReachability()
    }

    func runReachabilityChecks(
        model: AppModel,
        entries: [(SSHConfigEntry, SSHHostReachabilityTarget)],
        directoryPath: String,
        generation: Int,
        initialErrorCount: Int
    ) async {
        var errorCount = initialErrorCount
        let reachabilityTimeout: Duration = .seconds(3)
        let maximumConcurrentHostChecks = 8

        for batchStart in stride(from: 0, to: entries.count, by: maximumConcurrentHostChecks) {
            if Task.isCancelled {
                return
            }

            let batchEnd = min(batchStart + maximumConcurrentHostChecks, entries.count)
            let batch = Array(entries[batchStart..<batchEnd])

            let results = await withTaskGroup(
                of: (SSHConfigEntry.ID, SSHHostReachabilityCheckResult).self,
                returning: [(SSHConfigEntry.ID, SSHHostReachabilityCheckResult)].self
            ) { group in
                for (entry, target) in batch {
                    let checker = model.hostReachabilityChecker
                    group.addTask {
                        let result = await checker.check(
                            target: target,
                            timeout: reachabilityTimeout
                        )
                        return (entry.id, result)
                    }
                }

                var collected: [(SSHConfigEntry.ID, SSHHostReachabilityCheckResult)] = []
                for await result in group {
                    collected.append(result)
                }
                return collected
            }

            guard isCurrentReachabilityRun(generation: generation, directoryPath: directoryPath) else {
                return
            }

            for (entryID, result) in results {
                switch result {
                case .reachable:
                    configHostStatuses[entryID] = .reachable
                case .unreachable:
                    configHostStatuses[entryID] = .unreachable
                case .error:
                    configHostStatuses[entryID] = .error
                    errorCount += 1
                }
            }
        }

        guard isCurrentReachabilityRun(generation: generation, directoryPath: directoryPath) else {
            return
        }

        isCheckingConfigHosts = false
        configHostReachabilityTask = nil

        if errorCount > 0 {
            showConfigReachabilityErrorSummary(count: errorCount)
        }
    }

    func isCurrentReachabilityRun(generation: Int, directoryPath: String) -> Bool {
        generation == configHostCheckGeneration && directoryPath == sshDirectoryPath
    }
}
