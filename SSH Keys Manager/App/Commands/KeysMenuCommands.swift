import AppKit
import SwiftUI

/// Keys app menu: the SSH keys area's commands. Every action of the area —
/// toolbar, detail pane, row context menu — also lives here (HIG
/// the-menu-bar.md / context-menus.md: the menu bar lists all of the app's
/// commands), with identical enable states and read-only gating: mutations
/// of existing files (rename, edit comment, passphrase, delete) disable in
/// read-only mode; copying, duplicating (creates new files), generating
/// (creates new files), refreshing, and revealing stay available. Titles
/// are STABLE (the-menu-bar.md): one "Change Passphrase…" item even though
/// the toolbar menu switches between Add/Change labels — the presented
/// sheet follows the selected key's state. No keyboard shortcuts were
/// added: the existing ⌘N/⌘R/⇧⌘R ride the KeysShortcutRouter's physical
/// key codes, and new shortcuts would need layout-independent matching
/// (owner's RussianWin layout).
struct KeysMenuCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
        CommandMenu("Keys") {
            Button("Generate New Key…") {
                model.activeKeySheet = .generateKey
            }
            .keyboardShortcut("n", modifiers: .command)
            // Sheets do not block the menu bar on macOS: while any sheet is
            // presented, the sheet-OPENING commands are inert (owner round 8
            // F1 ghost-sheet hole) — gating disabled rather than no-op so
            // the state stays visible in the menu.
            .disabled(model.hasActiveSheet)

            Divider()

            Button("Copy Public Key") {
                Task { await model.copySelectedPublicKey() }
            }
            .disabled(!model.canCopySelectedPublicKey)

            Button("Copy Private Key") {
                Task { await model.copySelectedPrivateKey() }
            }
            .disabled(!model.canCopySelectedPrivateKey)

            Button("Copy Fingerprint") {
                model.copySelectedFingerprint()
            }
            .disabled(!model.hasSelectedKey)

            copyPathButton("Copy Public Key Path", path: model.selectedKey?.publicKeyPath)
            copyPathButton("Copy Private Key Path", path: model.selectedKey?.privateKeyPath)

            Divider()

            // Sheet-presenting commands CAPTURE the selected key at action
            // time (owner round 8 F1): the sheet's case carries its target,
            // so a later filter change cannot retarget the sheet's
            // operation onto a different key.
            Button("Rename…") {
                if let key = model.selectedKey {
                    model.presentKeyDetailSheet(.rename(key))
                }
            }
            .disabled(!model.hasSelectedKey || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Edit Comment…") {
                if let key = model.selectedKey {
                    model.presentKeyDetailSheet(.editComment(key))
                }
            }
            .disabled(!model.canEditSelectedKeyComment || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Change Passphrase…") {
                if let key = model.selectedKey {
                    model.presentKeyDetailSheet(model.keyDetailSheetForPassphrase(for: key))
                }
            }
            .disabled(!model.canChangeSelectedKeyPassphrase || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Duplicate…") {
                if let key = model.selectedKey {
                    model.presentKeyDetailSheet(.duplicate(key))
                }
            }
            .disabled(!model.hasSelectedKey || model.hasActiveSheet)

            Button("Reveal Key in Finder") {
                model.revealSelectedKeyInFinder()
            }
            .disabled(!model.hasSelectedKey)

            Button("Delete…", role: .destructive) {
                if let key = model.selectedKey {
                    model.presentKeyDetailSheet(.delete(key))
                }
            }
            .disabled(!model.hasSelectedKey || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Divider()

            Button("Refresh Keys") {
                model.loadKeys()
            }
            .keyboardShortcut("r", modifiers: .command)

            Button("Reveal SSH Directory") {
                model.revealSSHDirectoryInFinder()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Divider()

            sortSection

            filterSection
        }
    }

    private func copyPathButton(_ title: LocalizedStringKey, path: String?) -> some View {
        Button(title) {
            if let path {
                model.keyActions.copyToPasteboard(path)
            }
        }
        .disabled(path == nil)
    }

    /// Sort order, checkmarked — mirrors the toolbar's `SortOrderMenu`
    /// (HIG: the sort control must also be reachable from the menu bar).
    private var sortSection: some View {
        Picker("Sort Order", selection: $model.keySortOrder) {
            ForEach(SSHKeySortOrder.allCases) { order in
                Text(order.title).tag(order)
            }
        }
        .pickerStyle(.inline)
    }

    /// List filter, checkmarked — mirrors the toolbar's `SSHKeyFilterMenu`:
    /// All (default, owner decision PR #17 remark 2), Complete Pairs, Other
    /// Files, each with its live count.
    private var filterSection: some View {
        Picker("Filter", selection: $model.selectedKeyList) {
            ForEach(SSHKeyListKind.allCases) { kind in
                Text("\(kind.title) (\(count(for: kind)))").tag(kind)
            }
        }
        .pickerStyle(.inline)
    }

    private func count(for kind: SSHKeyListKind) -> Int {
        switch kind {
        case .all:
            return model.keys.count + model.otherKeys.count
        case .completePairs:
            return model.keys.count
        case .otherKeys:
            return model.otherKeys.count
        }
    }
}
