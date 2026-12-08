import SwiftUI

struct AppShellView: View {
    @Bindable var model: AppModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            Tab(AppTab.keys.title, systemImage: AppTab.keys.systemImage, value: AppTab.keys) {
                SSHKeysView(model: model)
                    .navigationTitle(AppTab.keys.windowTitle)
            }

            Tab(AppTab.config.title, systemImage: AppTab.config.systemImage, value: AppTab.config) {
                SSHConfigView(model: model)
                    .navigationTitle(AppTab.config.windowTitle)
            }
        }
        .toolbar {
            if model.isReadOnlyModeEnabled {
                ToolbarItem(placement: .status) {
                    ReadOnlyModeStatusBadge()
                }
            }
        }
        .notificationOverlay($model.notification)
        .sheet(item: $model.activeKeySheet) { sheet in
            keyAreaSheetContent(sheet)
        }
        .sheet(item: $model.activeKeyDetailSheet) { sheet in
            keyDetailSheetContent(sheet)
        }
        .sheet(item: $model.activeConfigSheet) { sheet in
            configSheetContent(sheet)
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

    @ViewBuilder
    private func configSheetContent(_ sheet: SSHConfigSheet) -> some View {
        switch sheet {
        case .add:
            AddSSHConfigHostView(
                configPath: SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath),
                identityFileOptions: model.availableIdentityFileOptions,
                onSave: model.addConfigHost
            )
        case .edit(let entry):
            EditSSHConfigHostView(
                entry: entry,
                configPath: SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath),
                identityFileOptions: model.availableIdentityFileOptions,
                onSave: { request in
                    try await model.updateConfigHost(entry, with: request)
                }
            )
        case .delete(let entry):
            DeleteSSHConfigHostView(entry: entry) {
                model.selectedConfigEntryID = entry.id
                try await model.deleteSelectedConfigEntry()
            }
        }
    }
}

/// Status chip in the window toolbar while the app runs in read-only mode.
/// It rides the system's status placement at the shell level, so the toolbar
/// — the same bar that hosts the tab bar — frames it on both tabs instead of
/// the chip floating over content. It reports state; it is not an action.
/// The toolbar renders plain Labels icon-only, so the title-and-icon style
/// keeps the chip's text visible.
struct ReadOnlyModeStatusBadge: View {
    var body: some View {
        Label("Read-only", systemImage: "checkmark.circle.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
            .accessibilityLabel("Read-only mode is enabled")
    }
}
