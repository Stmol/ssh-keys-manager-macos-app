import AppKit
import SwiftUI

/// Routes the keyboard shortcuts of the app menus at the application level.
/// A SwiftUI CommandMenu registers its keyboard shortcuts only after the menu
/// has been opened once, so on a freshly launched app the shortcuts of a
/// never-opened menu do nothing — even though AppKit matches the closed
/// items. The router reads the shared model directly, so the shortcuts work
/// in every menu and window-focus state (including while the settings window
/// is key) with the live values. ⌥⌘S (the system sidebar-collapse shortcut)
/// is swallowed here: the sidebar never hides (owner decision, round 6), so
/// the shortcut has no action and AppKit's collapse path is blocked.
///
/// ⌘N and ⌘R act on the ACTIVE area, matching the menu items that display
/// them on both areas: ⌘N opens the active area's "New" command — Generate
/// New Key on the Keys tab, Add Host Entry on the Config tab — and never
/// switches tabs; in read-only mode the key-area sheet still opens (creating
/// a new key file is allowed), while the config command is inert because
/// adding a host writes to the existing config file. ⌘R reloads the active
/// area's data; both loads are read-only-safe. ⇧⌘R reveals the SSH directory.
final class KeysShortcutRouter {
    private static var monitor: Any?

    static func installIfNeeded(model: AppModel) {
        guard monitor == nil else {
            return
        }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // The sidebar is a permanent content column (owner decision
            // 2026-12-09, round 6): the system sidebar-collapse shortcut
            // (⌥⌘S) is swallowed so no collapse path remains. The toggle
            // button is removed and no menu item exists, so this shortcut is
            // the only remaining delivery path. Matched on the modifier
            // SUBSET plus the PHYSICAL key code: device-dependent bits (e.g.
            // nonCoalesced) ride along on some key events, and the option
            // modifier changes the reported character on some keyboard
            // layouts (e.g. "ы" on the Russian layout), so the character
            // string cannot be trusted here.
            if modifiers.contains(.command), modifiers.contains(.option),
               event.keyCode == 1, // kVK_ANSI_S
               !modifiers.contains(.shift), !modifiers.contains(.control) {
                return nil
            }

            // ⌘N, ⌘R and ⇧⌘R are matched on the PHYSICAL key code, never the
            // character string: on a non-Latin keyboard layout (e.g.
            // RussianWin) the character reported for the same physical key
            // is Cyrillic, so a character match would MISS the event, hand
            // it to AppKit's menu key-equivalent walk, and the duplicate ⌘N
            // menu items (Keys > Generate New Key… and Config > Add Host
            // Entry…) would resolve it to the wrong area's command — the
            // round-9 regression (⌘N opening Add Host on the Keys tab,
            // reproduced live under RussianWin). The modifier check is a
            // SUBSET test, not exact equality: device-dependent bits are
            // stripped above and other device-independent bits (e.g.
            // .function) ride along on some keyboards.
            let isCommand = modifiers.contains(.command)
            let hasShift = modifiers.contains(.shift)
            let hasOption = modifiers.contains(.option)
            let hasControl = modifiers.contains(.control)

            if isCommand, !hasShift, !hasOption, !hasControl,
               event.keyCode == 45 { // kVK_ANSI_N
                // The router runs BEFORE AppKit's menu key-equivalent
                // walk, so the menu items' own .disabled state never
                // gates the keyboard path (round 9 G1): the router must
                // apply the same rules itself — no second sheet while
                // one is open (round 8 F1's ghost-sheet morph), and the
                // config branch respects the missing-config gate that
                // the toolbar and menu item already enforce (round 8 F3).
                guard !model.hasActiveSheet else {
                    return nil
                }

                switch model.selectedTab {
                case .keys:
                    model.activeKeySheet = .generateKey
                case .config:
                    guard !model.isReadOnlyModeEnabled, !model.isConfigFileMissing else {
                        return nil
                    }
                    model.activeConfigSheet = .add
                }
                return nil
            }

            if isCommand, !hasOption, !hasControl,
               event.keyCode == 15 { // kVK_ANSI_R
                if hasShift {
                    model.revealSSHDirectoryInFinder()
                } else {
                    switch model.selectedTab {
                    case .keys:
                        model.loadKeys()
                    case .config:
                        model.loadConfig()
                    }
                }
                return nil
            }

            return event
        }
    }
}
