import SwiftUI

struct SSHKeysView: View {
    @Bindable var model: AppModel

    /// Shared sidebar visibility (owner decision 2026-12-09, round 3): one
    /// model-owned source of truth drives both area split views, so the
    /// sidebar collapses and restores in sync across tabs.
    private var sidebarVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { model.isSidebarShown ? .all : .detailOnly },
            set: { model.isSidebarShown = $0 != .detailOnly }
        )
    }

    var body: some View {
        NavigationSplitView(columnVisibility: sidebarVisibility) {
            SSHKeysSidebar(
                keys: model.displayedKeys,
                sshDirectoryPath: model.sshDirectoryPath,
                isLoading: model.isLoadingKeys,
                errorMessage: model.keyErrorMessage,
                canRevealSSHDirectory: model.canRevealSSHDirectoryInFinder,
                onRevealDirectory: {
                    model.revealSSHDirectoryInFinder()
                },
                searchText: $model.searchText,
                rowActions: keyRowActions,
                selectedKeyID: $model.selectedKeyID
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 320, max: 480)
            .toolbar {
                // Unified order across both areas (owner decision round 3):
                // [refresh] [sort] [area-specific: filter] [add/primary].
                // The items stay installed in both collapse states and only
                // their content empties (owner round 4). The emptiness
                // follows the DEFERRED toolbar-content phase so AppKit never
                // rebuilds the section's item viewers inside the column
                // animation (owner round 5, hunt findings).
                ToolbarItem(placement: .primaryAction) {
                    if model.isSidebarToolbarContentShown {
                        Button {
                            model.loadKeys()
                        } label: {
                            Label("Refresh Keys", systemImage: "arrow.clockwise")
                        }
                        .font(.body.weight(.medium))
                        .disabled(model.isLoadingKeys)
                        .help("Refresh SSH keys from the selected directory")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if model.isSidebarToolbarContentShown {
                        SortOrderMenu(
                            sortOrder: $model.keySortOrder,
                            help: "Sort SSH keys",
                            accessibilityLabel: "Sort SSH keys"
                        )
                        .font(.body.weight(.medium))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if model.isSidebarToolbarContentShown {
                        SSHKeyFilterMenu(
                            selectedList: $model.selectedKeyList,
                            completePairCount: model.keys.count,
                            otherKeyCount: model.otherKeys.count
                        )
                        .font(.body.weight(.medium))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if model.isSidebarToolbarContentShown {
                        generateKeyButton
                    }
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
        .toolbar {
            // The primary action survives collapsing (owner round 2). Its
            // visibility follows the same deferred phase as the sidebar-
            // column items, so it stays on screen through the column
            // animation instead of swapping at the press (owner round 5).
            ToolbarItem(placement: .navigation) {
                if !model.isSidebarToolbarContentShown {
                    generateKeyButton
                }
            }
        }
        .task(id: model.sshDirectoryPath) {
            await model.loadKeysIfNeeded()
        }
    }

    /// Primary action of the keys area. Attached to the sidebar column while
    /// it is shown (leading cluster above the list); attached to the split
    /// view at the leading edge when the sidebar is collapsed, so it is the
    /// one action that survives collapsing (owner decision 2026-12-09).
    /// One symbol weight (medium) across every toolbar action (round 4).
    private var generateKeyButton: some View {
        Button {
            model.activeKeySheet = .generateKey
        } label: {
            Label("Generate New Key", systemImage: "plus")
        }
        .font(.body.weight(.medium))
        .disabled(model.isLoadingKeys)
        .help("Generate a new private and public SSH key pair")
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
