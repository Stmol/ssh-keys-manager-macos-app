import AppKit
import SwiftUI

/// Config app menu: the SSH config area's commands, complete (HIG H1): Add,
/// Edit, Delete for the selected entry, refresh, reachability, and the sort
/// order. Every entry mutation writes to the existing config file, so Add /
/// Edit / Delete disable in read-only mode; refresh and reachability checks
/// are read-only-safe.
struct ConfigMenuCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
        CommandMenu(L10n.text("Config")) {
            Button(L10n.text("Add Host Entry…")) {
                model.activeConfigSheet = .add
            }
            .keyboardShortcut("n", modifiers: .command)
            // Identical states with every other Add Host entry point
            // (owner round 8 F3): the toolbar Add button gates on the
            // missing config file too, so the menu item does as well.
            .disabled(model.isConfigFileMissing || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button(L10n.text("Edit Host…")) {
                if let entry = model.selectedConfigEntry {
                    model.activeConfigSheet = .edit(entry)
                }
            }
            .disabled(!model.hasSelectedConfigEntry || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button(L10n.text("Delete Host…"), role: .destructive) {
                if let entry = model.selectedConfigEntry {
                    model.activeConfigSheet = .delete(entry)
                }
            }
            .disabled(!model.hasSelectedConfigEntry || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Divider()

            Button(L10n.text("Refresh Config")) {
                model.loadConfig()
            }
            .keyboardShortcut("r", modifiers: .command)

            Button(L10n.text("Check Host Reachability")) {
                model.checkConfigHostReachability()
            }

            Divider()

            Picker(L10n.text("Sort Order"), selection: $model.configSortOrder) {
                ForEach(SSHConfigSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)
        }
    }
}
