import Foundation

@MainActor
struct WorkspaceMutationRunner {
    private unowned let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    func runKeyMutation<T>(
        requiresWriteAccess: Bool = true,
        resetError: Bool = true,
        _ operation: (_ directoryPath: String) async throws -> T
    ) async throws -> T {
        try guardWriteAccessIfNeeded(requiresWriteAccess)
        let directoryPath = model.sshDirectoryPath
        return try await model.withKeyOperation(resetError: resetError) {
            try await operation(directoryPath)
        }
    }

    func runConfigMutation<T>(
        requiresWriteAccess: Bool = true,
        resetError: Bool = true,
        resetMissingFlag: Bool = true,
        _ operation: (_ directoryPath: String) async throws -> T
    ) async throws -> T {
        try guardWriteAccessIfNeeded(requiresWriteAccess)
        let directoryPath = model.sshDirectoryPath
        return try await model.withConfigOperation(
            resetError: resetError,
            resetMissingFlag: resetMissingFlag
        ) {
            try await operation(directoryPath)
        }
    }

    /// Read-only mode can be turned on while an operation waits. Call this
    /// again before a later write in the same operation.
    func guardWriteAccess() throws {
        guard model.isReadOnlyModeEnabled else {
            return
        }

        model.rejectReadOnlyModeMutation()
        throw ReadOnlyModeRestrictionError.unavailable
    }

    func isCurrentWorkspace(_ directoryPath: String) -> Bool {
        directoryPath == model.sshDirectoryPath
    }

    /// Restores the selection after a mutation while PRESERVING the user's
    /// current filter (owner round 8 F2): the target is selected when it is
    /// visible under the current filter; only when it is not (a freshly
    /// generated pair under "Other Files") does the filter move — to All,
    /// the owner's default (PR #17 remark 2), never a forced kind.
    func restoreSelectedKey(_ selectedKeyID: SSHKeyItem.ID) {
        if model.displayedKeys.contains(where: { $0.id == selectedKeyID }) {
            model.selectedKeyID = selectedKeyID
            return
        }

        model.selectedKeyList = .all
        if model.displayedKeys.contains(where: { $0.id == selectedKeyID }) {
            model.selectedKeyID = selectedKeyID
        } else {
            model.selectedKeyID = model.displayedKeys.first?.id
        }
    }

    func selectNextVisibleKey(afterDeletingAt previousIndex: Int) {
        let visibleKeys = model.displayedKeys

        if visibleKeys.isEmpty {
            model.selectedKeyID = nil
            return
        }

        let nextIndex = min(previousIndex, visibleKeys.count - 1)
        model.selectedKeyID = visibleKeys[nextIndex].id
    }

    func restoreSelectedConfigEntry(
        host: String? = nil,
        fallbackID: SSHConfigEntry.ID? = nil,
        preferLastHostMatch: Bool = false
    ) {
        if let fallbackID,
           model.originalConfigEntries.contains(where: { $0.id == fallbackID }) {
            model.selectedConfigEntryID = fallbackID
            return
        }

        if let host {
            let matchedEntry = preferLastHostMatch
                ? model.originalConfigEntries.last(where: { $0.host == host })
                : model.originalConfigEntries.first(where: { $0.host == host })

            if let matchedEntry {
                model.selectedConfigEntryID = matchedEntry.id
                return
            }
        }

        model.selectedConfigEntryID = model.configEntries.first?.id
    }

    func selectNextConfigEntry(afterDeletingAt previousIndex: Int) {
        guard !model.configEntries.isEmpty else {
            model.selectedConfigEntryID = nil
            return
        }

        let nextIndex = min(previousIndex, model.configEntries.count - 1)
        model.selectedConfigEntryID = model.configEntries[nextIndex].id
    }

    private func guardWriteAccessIfNeeded(_ requiresWriteAccess: Bool) throws {
        if requiresWriteAccess {
            try guardWriteAccess()
        }
    }
}
