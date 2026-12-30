import AppKit
import SwiftUI

/// Keeps the closed-menu enable state of the read-only gated commands in sync
/// with the model. SwiftUI Commands re-read their menu content only when a
/// menu opens (or the scene graph rebuilds), so a closed menu item keeps the
/// state of the last evaluation; this writes the live state instead. The model
/// is shared by every window and scene, so this works regardless of which one
/// is focused. Open menus and clicks keep using SwiftUI's own live evaluation.
///
/// The gating follows the model's mutation rules, not the old phase-2 note:
/// generating a new key file is allowed in read-only mode (it creates a new
/// file; `generateKey` runs without write access), so "Generate New Key…" is
/// always enabled. Every command that mutates an EXISTING file tracks the
/// read-only flag: "Add Host Entry…", "Rename…", "Edit Comment…", "Change
/// Passphrase…", "Delete…" (keys), "Edit Host…", "Delete Host…" (config).
final class ReadOnlyMenuValidation {
    private static var isInstalled = false

    private let model: AppModel

    private init(model: AppModel) {
        self.model = model
    }

    static func installIfNeeded(model: AppModel) {
        guard !isInstalled else {
            return
        }

        isInstalled = true
        ReadOnlyMenuValidation(model: model).observe()
    }

    private func observe() {
        withObservationTracking {
            _ = model.isReadOnlyModeEnabled
        } onChange: {
            Task { @MainActor in
                self.observe()
                self.apply()
            }
        }
        apply()
    }

    private func apply() {
        let canMutateExistingFiles = !model.isReadOnlyModeEnabled

        // Every read-only-gated menu item (HIG H1 added the selected-key
        // and selected-host groups): SwiftUI Commands re-read their content
        // only when a menu opens, so the closed menu keeps the state of the
        // last evaluation — this writes the live state instead. Items whose
        // enable state also depends on the selection (Rename…, Edit
        // Comment…, Change Passphrase…, Delete…) get the read-only state
        // here; their selection-dependent refinement happens when the menu
        // opens and SwiftUI re-evaluates. Duplicate… and Generate New Key…
        // create new files and never gate on read-only.
        for (title, isEnabled) in [
            (L10n.text("Generate New Key…"), true),
            (L10n.text("Add Host Entry…"), canMutateExistingFiles),
            (L10n.text("Rename…"), canMutateExistingFiles),
            (L10n.text("Edit Comment…"), canMutateExistingFiles),
            (L10n.text("Change Passphrase…"), canMutateExistingFiles),
            (L10n.text("Delete…"), canMutateExistingFiles),
            (L10n.text("Edit Host…"), canMutateExistingFiles),
            (L10n.text("Delete Host…"), canMutateExistingFiles),
        ] {
            firstMenuItem(titled: title)?.isEnabled = isEnabled
        }
    }

    private func firstMenuItem(titled title: String, in menu: NSMenu? = NSApp.mainMenu) -> NSMenuItem? {
        guard let menu else {
            return nil
        }

        for item in menu.items {
            if item.title == title {
                return item
            }

            if item.hasSubmenu, let found = firstMenuItem(titled: title, in: item.submenu) {
                return found
            }
        }

        return nil
    }
}
