import SwiftUI

struct SSHKeysView: View {
    @Bindable var model: AppModel

    var body: some View {
        SSHKeysSidebar(
            keys: model.displayedKeys,
            sshDirectoryPath: model.sshDirectoryPath,
            isLoading: model.isLoadingKeys,
            errorMessage: model.keyErrorMessage,
            canRevealSSHDirectory: model.isSSHDirectoryRevealable,
            onRevealDirectory: {
                model.revealSSHDirectoryInFinder()
            },
            emptyStateContent: SSHKeysSidebarEmptyState.content(
                totalKeyCount: model.keys.count + model.otherKeys.count,
                onGenerateKey: {
                    model.activeKeySheet = .generateKey
                }
            ),
            searchText: $model.searchText,
            rowActions: keyRowActions,
            selectedKeyID: $model.selectedKeyID
        )
    }

    var detail: some View {
        SSHKeyDetailView(
            key: model.selectedKey,
            emptyState: keyDetailEmptyState,
            isReadOnlyModeEnabled: model.isReadOnlyModeEnabled,
            actions: SSHKeyDetailActions(
                reveal: {
                    model.revealSelectedKeyInFinder()
                },
                copyPublicKey: {
                    await model.copySelectedPublicKey()
                },
                copyPrivateKey: {
                    await model.copySelectedPrivateKey()
                },
                copyFingerprint: {
                    model.copySelectedFingerprint()
                },
                rename: { newName in
                    try await model.renameSelectedKey(to: newName)
                },
                duplicate: { newName in
                    try await model.duplicateSelectedKey(to: newName)
                },
                updateComment: { comment in
                    try await model.updateSelectedKeyComment(comment)
                },
                changePassphrase: { oldPassphrase, newPassphrase in
                    try await model.changeSelectedKeyPassphrase(
                        oldPassphrase: oldPassphrase,
                        newPassphrase: newPassphrase
                    )
                },
                delete: {
                    try await model.deleteSelectedKey()
                },
                presentSheet: { sheet in
                    model.activeKeyDetailSheet = sheet
                }
            )
        )
        .task(id: model.sshDirectoryPath) {
            await model.loadKeysIfNeeded()
        }
    }

    /// Context-menu actions for key rows. Sheet-presenting actions select the
    /// row first: the sheets present the model's selected key. Generating and
    /// duplicating stay available in read-only mode; renaming and deleting
    /// mutate existing files and disable in read-only mode.
    private var keyRowActions: SSHKeyRowActions {
        SSHKeyRowActions(
            canMutateExistingFiles: !model.isReadOnlyModeEnabled,
            copyPublicKey: { key in
                Task {
                    await model.copyPublicKey(for: key)
                }
            },
            copyPrivateKey: { key in
                Task {
                    await model.copyPrivateKey(for: key)
                }
            },
            copyFingerprint: { key in
                model.copyFingerprint(for: key)
            },
            rename: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .rename(key)
            },
            duplicate: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .duplicate(key)
            },
            reveal: { key in
                model.revealKeyInFinder(key)
            },
            delete: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .delete(key)
            }
        )
    }

    private var keyDetailEmptyState: AppEmptyStateContent {
        if model.isLoadingKeys {
            return AppEmptyStateContent(
                title: "Loading SSH Keys",
                message: "Please wait while the app reads the selected SSH workspace.",
                systemImage: "arrow.clockwise"
            )
        }

        if let errorMessage = model.keyErrorMessage {
            return AppEmptyStateContent(
                title: "SSH Keys Unavailable",
                message: errorMessage,
                systemImage: "exclamationmark.triangle"
            )
        }

        return AppEmptyStateContent(
            title: "Select a Key",
            message: "Choose a key in the sidebar to display its details.",
            systemImage: "key"
        )
    }
}

extension AppSidebarToolbar {
    var keysActions: some View {
        SidebarToolbarActions(
            width: $model.sidebarWidth,
            overflowHelp: "Refresh, sort, and filter SSH keys",
            primary: generateKeyButton
        ) { isWide in
            ToolbarRefreshButton(
                title: "Refresh Keys",
                help: "Refresh SSH keys from the selected directory",
                isDisabled: model.isLoadingKeys
            ) {
                model.loadKeys()
            }

            SortOrderMenu(
                sortOrder: $model.keySortOrder,
                help: "Sort SSH keys",
                accessibilityLabel: "Sort SSH keys",
                showsIconOnlyLabel: isWide
            )

            SSHKeyFilterMenu(
                selectedList: $model.selectedKeyList,
                completePairCount: model.keys.count,
                otherKeyCount: model.otherKeys.count,
                showsIconOnlyLabel: isWide
            )
        }
    }

    private var generateKeyButton: some View {
        Button("Generate New Key", systemImage: "plus") {
            model.activeKeySheet = .generateKey
        }
        .font(.body.weight(.medium))
        .disabled(model.isLoadingKeys)
        // State-aware help (owner decision, PR #17 review round 7): the
        // button deliberately STAYS enabled in read-only mode — generating
        // creates brand-new files, which read-only allows — so the tooltip
        // states the policy instead of leaving the enabled button reading
        // as an oversight.
        .help(model.isReadOnlyModeEnabled
            ? "Read-only mode blocks changes to existing files. Creating new files stays allowed."
            : "Generate a new private and public SSH key pair")
    }
}
