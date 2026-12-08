import SwiftUI

struct SSHKeysView: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            SSHKeysSidebar(
                keys: model.displayedKeys,
                completePairCount: model.keys.count,
                otherKeyCount: model.otherKeys.count,
                sshDirectoryPath: model.sshDirectoryPath,
                isLoading: model.isLoadingKeys,
                errorMessage: model.keyErrorMessage,
                canRevealSSHDirectory: model.canRevealSSHDirectoryInFinder,
                onRevealDirectory: {
                    model.revealSSHDirectoryInFinder()
                },
                onRefresh: {
                    model.loadKeys()
                },
                onGenerateKeyRequest: {
                    model.activeKeySheet = .generateKey
                },
                selectedList: $model.selectedKeyList,
                sortOrder: $model.keySortOrder,
                selectedKeyID: $model.selectedKeyID,
                searchText: $model.searchText
            )

            Divider()

            SSHKeyDetailView(
                key: model.selectedKey,
                emptyState: keyDetailEmptyState,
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: model.sshDirectoryPath) {
            await model.loadKeysIfNeeded()
        }
        .toolbar {
            ToolbarItem {
                if model.isReadOnlyModeEnabled {
                    ReadOnlyModeStatusBadge()
                }
            }
        }
        .sheet(item: $model.activeKeySheet) { sheet in
            keyAreaSheetContent(sheet)
        }
        .sheet(item: $model.activeKeyDetailSheet) { sheet in
            keyDetailSheetContent(sheet)
        }
    }

    @ViewBuilder
    private func keyAreaSheetContent(_ sheet: SSHKeysSheet) -> some View {
        switch sheet {
        case .generateKey:
            GenerateSSHKeyView(
                sshDirectoryPath: model.sshDirectoryPath,
                availableKeyName: { baseName in
                    await model.availableKeyName(for: baseName)
                },
                onGenerate: { request in
                    try await model.generateKey(request)
                }
            )
        }
    }

    @ViewBuilder
    private func keyDetailSheetContent(_ sheet: SSHKeyDetailSheet) -> some View {
        if let key = model.selectedKey {
            switch sheet {
            case .editComment:
                EditSSHKeyCommentView(
                    keyName: key.name,
                    initialComment: key.comment == "No comment" ? "" : key.comment,
                    onSave: { comment in
                        try await model.updateSelectedKeyComment(comment)
                    }
                )
            case .changePassphrase:
                ChangeSSHKeyPassphraseView(
                    keyName: key.name,
                    onSave: { oldPassphrase, newPassphrase in
                        try await model.changeSelectedKeyPassphrase(
                            oldPassphrase: oldPassphrase,
                            newPassphrase: newPassphrase
                        )
                    }
                )
            case .addPassphrase:
                AddSSHKeyPassphraseView(
                    keyName: key.name,
                    onSave: { newPassphrase in
                        try await model.changeSelectedKeyPassphrase(
                            oldPassphrase: "",
                            newPassphrase: newPassphrase
                        )
                    }
                )
            case .rename:
                SSHKeyNameEditorView(
                    mode: .rename,
                    key: key,
                    onSave: { newName in
                        try await model.renameSelectedKey(to: newName)
                    }
                )
            case .duplicate:
                SSHKeyNameEditorView(
                    mode: .duplicate,
                    key: key,
                    onSave: { newName in
                        try await model.duplicateSelectedKey(to: newName)
                    }
                )
            case .delete:
                DeleteSSHKeyConfirmationView(
                    key: key,
                    onDelete: {
                        try await model.deleteSelectedKey()
                    }
                )
            }
        }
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

        switch model.selectedKeyList {
        case .completePairs where model.keys.isEmpty:
            return AppEmptyStateContent(
                title: "Select a Key",
                message: "Choose a key in the sidebar to display its details.",
                systemImage: "key"
            )
        case .otherKeys where model.otherKeys.isEmpty:
            return AppEmptyStateContent(
                title: "Select a Key",
                message: "Choose a key in the sidebar to display its details.",
                systemImage: "key"
            )
        default:
            return AppEmptyStateContent(
                title: "Select a Key",
                message: "Choose a key in the sidebar to display its details.",
                systemImage: "key"
            )
        }
    }
}
