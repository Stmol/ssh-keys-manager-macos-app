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
                ToolbarItem(placement: .primaryAction) {
                    ReadOnlyModeStatusBadge()
                        // The shell-level trailing slot ends ~4pt from the
                        // window edge; every content pane in the app keeps a
                        // 20pt margin from the window edge (the detail card's
                        // `.padding(20)` line), so the badge pads the
                        // remaining distance to sit on that same line
                        // (owner decision, PR #17 review round 5).
                        .padding(.trailing, 16)
                }
                // The system frames every toolbar item with the shared
                // Liquid Glass capsule (the same pill as the tab bar). The
                // owner rejects that for this badge (PR #17 review round 4):
                // it is a flat status chip, so the item opts out of the
                // shared background and the badge draws its own thin
                // capsule instead.
                .sharedBackgroundVisibility(.hidden)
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

    /// Key-detail sheet content. The sheet's case carries its target key
    /// (PR #17 review round 8 F1), so the sheet renders the CAPTURED key —
    /// not the live selection — and every action calls the model's
    /// captured-key operation (`deleteKey`, `renameKey`, …): a filter
    /// toggle from the menu bar mid-sheet can move or empty the live
    /// selection, but the acted-on key stays the presented one.
    @ViewBuilder
    private func keyDetailSheetContent(_ sheet: SSHKeyDetailSheet) -> some View {
        let key = sheet.key

        switch sheet {
        case .editComment:
            EditSSHKeyCommentView(
                keyName: key.name,
                initialComment: key.comment == "No comment" ? "" : key.comment,
                onSave: { comment in
                    try await model.updateKeyComment(key, comment: comment)
                }
            )
        case .changePassphrase:
            ChangeSSHKeyPassphraseView(
                keyName: key.name,
                onSave: { oldPassphrase, newPassphrase in
                    try await model.changeKeyPassphrase(
                        key,
                        oldPassphrase: oldPassphrase,
                        newPassphrase: newPassphrase
                    )
                }
            )
        case .addPassphrase:
            AddSSHKeyPassphraseView(
                keyName: key.name,
                onSave: { newPassphrase in
                    try await model.changeKeyPassphrase(
                        key,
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
                    try await model.renameKey(key, to: newName)
                }
            )
        case .duplicate:
            SSHKeyNameEditorView(
                mode: .duplicate,
                key: key,
                onSave: { newName in
                    try await model.duplicateKey(key, to: newName)
                }
            )
        case .delete:
            DeleteSSHKeyConfirmationView(
                key: key,
                onDelete: {
                    try await model.deleteKey(key)
                }
            )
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

/// Read-only status chip at the trailing edge of the window header while the
/// app runs in read-only mode. It reports state; it is not an action. Per the
/// owner's decision (PR #17 review round 4) it is the PRE-migration design's
/// badge restored: green text on a light-green thin capsule — the same shape
/// vocabulary as the list badges (caption2 semibold, 8/4 padding) — and it
/// opts out of the toolbar's shared Liquid Glass background so it never
/// takes the glassy pill treatment of the tab bar.
struct ReadOnlyModeStatusBadge: View {
    var body: some View {
        Label("Read-only", systemImage: "checkmark.circle.fill")
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.green)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.green.opacity(0.14), in: Capsule())
            .accessibilityLabel("Read-only mode is enabled")
    }
}
