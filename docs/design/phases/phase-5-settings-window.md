# Phase 5 — Settings window: Settings scene, real labels, status-item toggle

Goal: Settings leaves the main-window tab and becomes the standard macOS settings window (⌘,) with a single pane, labeled toggles, and a user choice for the menu bar item.

Depends on: phase 2 (AppTab/TabView), phase 1 (picker internals).
Design refs: [02-design-system.md](../02-design-system.md) §9. Audit: C2, H3, M7.

## Tasks

1. **Settings scene.** In `SSH_Keys_ManagerApp` add `Settings { SettingsView(model: model) }` (SwiftUI scene — provides the App menu "Settings…" item and ⌘, automatically). The window is titled "SSH Keys Manager Settings" (single pane, `settings.md › Desktop (macOS)`); do not add toolbar panes for 7 groups.
2. **Form layout.** Rebuild `SettingsView` as a `Form` in the settings window: the 7 InfoCards become 7 labeled sections (Read-only, Clipboard Safety, Menu Bar, SSH Keys Directory, SSH Config Formatting, SSH Config Backups, External Tools) with Section footers carrying today's secondary descriptions. `InfoCard` is not used here anymore (content-layer card chrome replaced by form rows).
3. **Toggles (fixes C2).** Every `Toggle("", isOn:)` becomes `Toggle(isOn:) { … }` whose label content is the row title plus its secondary description, so VoiceOver reads the full setting; keep `.help` tooltips. Same for `PrivateKeyCopyConfirmationRow` and `SSHSubfolderInclusionRow`.
4. **Pickers.** `AppFormMenuPicker` call sites already render native (phase 1); in the Form give them leading labels via `LabeledContent` ("Clear delay", "Indentation", "Backups kept", "Subfolders to include").
5. **Status item preference (M7).** Add `showsMenuBarItem` (default `true`) to `AppPreferences`/`AppModel`; `AppDelegate.configureStatusItem` installs/hides `StatusMenuController` accordingly; a "Show in menu bar" toggle joins the Menu Bar section next to the minimize behavior. Existing users keep the current behavior (default on).
6. **Tab cleanup.** Remove `.settings` from `AppTab` and the TabView (phase 2 left it); free ⌘3; remove `SettingsView` from `SelectedTabContentView`. The main window is Keys + Config only.
7. **Subfolder sheet.** Convert its `SearchField` to a standard inline `TextField` (rounded style) with "Search folders" placeholder; the sheet's checkbox list stays native `Toggle(.checkbox)`. After this, `SearchField.swift` and its wrapper should have zero call sites — delete the file **and its `project.pbxproj` entries** (this project uses explicit file references; xcodebuild fails on dangling references).
8. **Folder pickers.** `NSOpenPanel` flows are unchanged (native); the Choose/Reset buttons come from phase-1 `AppButton` internals.

## Acceptance

- [ ] ⌘, opens the settings window; the window has its own chrome, no tabs; App menu contains "Settings…".
- [ ] Main window has exactly two tabs; ⌘1/⌘2 work, ⌘3 does nothing (or is unassigned).
- [ ] VoiceOver reads every toggle with its description (V3 row 9); `Toggle(""` grep is clean (V4).
- [ ] Turning the status-item toggle off removes the menu bar icon and back on restores it, live.
- [ ] V1, V2, V3 (all rows), V4 clean for touched files (allow-list until phase 6: `NotificationBanner.swift` hand-mixed colors, `SettingsView.swift:46` heart color — both swept in phase 6).
