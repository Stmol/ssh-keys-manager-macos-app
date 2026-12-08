import SwiftUI

struct SSHKeysView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            SSHKeysSidebar(
                keys: model.displayedKeys,
                sshDirectoryPath: model.sshDirectoryPath,
                isLoading: model.isLoadingKeys,
                errorMessage: model.keyErrorMessage,
                canRevealSSHDirectory: model.canRevealSSHDirectoryInFinder,
                onRevealDirectory: {
                    model.revealSSHDirectoryInFinder()
                },
                rowActions: keyRowActions,
                selectedKeyID: $model.selectedKeyID
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 320, max: 480)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    SSHKeyFilterMenu(
                        selectedList: $model.selectedKeyList,
                        completePairCount: model.keys.count,
                        otherKeyCount: model.otherKeys.count
                    )
                }

                ToolbarItem(placement: .primaryAction) {
                    SortOrderMenu(
                        sortOrder: $model.keySortOrder,
                        help: "Sort SSH keys",
                        accessibilityLabel: "Sort SSH keys"
                    )
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.loadKeys()
                    } label: {
                        Label("Refresh Keys", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isLoadingKeys)
                    .help("Refresh SSH keys from the selected directory")
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.activeKeySheet = .generateKey
                    } label: {
                        Label("Generate New Key", systemImage: "plus")
                    }
                    .disabled(model.isLoadingKeys)
                    .help("Generate a new private and public SSH key pair")
                }
            }
        } detail: {
            SSHKeyDetailView(
                key: model.selectedKey,
                emptyState: keyDetailEmptyState,
                isReadOnlyModeEnabled: model.isReadOnlyModeEnabled,
                onReveal: {
                    model.revealSelectedKeyInFinder()
                },
                onCopyPublicKey: {
                    await model.copySelectedPublicKey()
                },
                onCopyPrivateKey: {
                    await model.copySelectedPrivateKey()
                },
                onCopyFingerprint: {
                    model.copySelectedFingerprint()
                },
                onRename: { newName in
                    try await model.renameSelectedKey(to: newName)
                },
                onDuplicate: { newName in
                    try await model.duplicateSelectedKey(to: newName)
                },
                onUpdateComment: { comment in
                    try await model.updateSelectedKeyComment(comment)
                },
                onChangePassphrase: { oldPassphrase, newPassphrase in
                    try await model.changeSelectedKeyPassphrase(
                        oldPassphrase: oldPassphrase,
                        newPassphrase: newPassphrase
                    )
                },
                onDelete: {
                    try await model.deleteSelectedKey()
                },
                onPresentSheet: { sheet in
                    model.activeKeyDetailSheet = sheet
                }
            )
        }
        .searchable(
            text: $model.searchText,
            placement: .toolbar,
            prompt: "Search keys"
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
                model.activeKeyDetailSheet = .rename
            },
            duplicate: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .duplicate
            },
            reveal: { key in
                model.revealKeyInFinder(key)
            },
            delete: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .delete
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
