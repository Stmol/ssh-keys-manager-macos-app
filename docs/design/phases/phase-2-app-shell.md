# Phase 2 — App shell: native TabView, toolbar, menu bar commands

Goal: the main window gets the native functional layer — Liquid Glass tab bar, real toolbar, full menu bar — replacing the custom header entirely.

Depends on: phase 1 (control internals).
Design refs: [02-design-system.md](../02-design-system.md) §9 structure. Audit: H2, H4, H6 (toolbar part), M6.

## Tasks

1. **Sheet state hoisting (prerequisite for menus, toolbar, context menus).** All sheet presentation state is view-local today and unreachable from `Commands`: generate lives in `SSHKeysSidebar` (`@State activeSheet: SSHKeysSidebarSheet?`, SSHKeysSidebar.swift:19/65/69), add/edit/delete host in `SSHConfigView` (SSHConfigView.swift:5/52), rename/duplicate/comment/passphrase/delete in `SSHKeyDetailContent` (SSHKeyDetailContent.swift:17/62). Move the three enums and their presentation state onto `AppModel` (e.g. `activeKeySheet`, `activeConfigSheet`, `activeKeyDetailSheet`), attach the `.sheet(item:)` modifiers at the area roots, and update the three views to set model state. No behavior change.
2. **TabView.** Delete `HeaderTabsView`, `HeaderTabPicker`, `HeaderTabButton`, `HeaderTabSelectionBackground` (HeaderTabsView.swift, whole file — also remove its `project.pbxproj` entries) and the `VStack`/`Divider` shell (AppShellView.swift:7-15). `AppShellView` becomes a `TabView` with `Tab` values from a slimmed `AppTab` (keep `.keys`, `.config`, `.settings` for now — phase 5 removes settings); keep `.notificationOverlay($model.notification)` (AppShellView.swift:15). Tab content is the existing `SelectedTabContentView` bodies.
3. **Read-only badge.** `HeaderReadOnlyModeBadge` moves from the header into a toolbar status item on the affected areas (a `Label` chip, `.font(.caption)`, `.foregroundStyle(.secondary)`); it is status, not an action (`toolbars.md › Actions`). If it cannot attach to the window toolbar before phase 3's split view exists, keep it as an overlay chip at the top-trailing of the tab content — the acceptance requires it visible in read-only mode either way.
4. **Menu bar (`Commands`).** Add to `SSH_Keys_ManagerApp`:
   - `Keys` app menu: Generate New Key… (⌘N), Refresh Keys (⌘R), Reveal SSH Directory (⇧⌘R) — Generate presents the model-owned sheet from task 1; Refresh/Reveal call `AppModel.loadKeys()` / `revealSSHDirectoryInFinder()`. **Read-only semantics (corrected 2026-12-08, verified in model code):** creating NEW key files is ALLOWED in read-only (`generateKey` → `runKeyMutation(requiresWriteAccess: false)`), so Generate New Key… never disables for read-only; only commands that modify EXISTING files disable (never hide, `the-menu-bar.md › Best practices`) — that is Add Host Entry… (`addConfigHost` → `runConfigMutation`, write-gated). **Deferred to phase 6:** ⌘N/⌘R must be area-aware (Keys tab → Generate/refresh keys, Config tab → Add Host Entry/refresh config); spec in phase-6-polish.md.
   - `Config` app menu: Add Host Entry…, Refresh Config, Check Host Reachability — Add presents the model-owned sheet; others call `AppModel.loadConfig()` / `checkConfigHostReachability()`.
   - Keep the system-provided File/Edit/View/Window/Help items; View menu keeps the system tab bar / full screen items.
   - Tab shortcuts ⌘1/⌘2 (⌘3 until phase 5) move to these menus as numbered items.
   - Menu wording: verb phrases, title case, `…` where more input follows (`menus.md › Labels`).
5. **Window title.** Title follows the active area ("SSH Keys" / "SSH Config"); never the app name (`toolbars.md › Titles`).
6. **Per-area toolbars (structure only here).** With `NavigationSplitView` still ahead (phase 3), place empty `.toolbar` scaffolding so nothing regresses: the window keeps the system titlebar/toolbar integration; do not paint any bar background.

## Out of scope

Sidebar/toolbar contents per area (search, sort, filter, primary actions — phase 3); Settings scene (phase 5).

## Acceptance

- [ ] Window chrome is native: Liquid Glass tab bar, no custom header, no `Divider()` under bars.
- [ ] Every command reachable from the menu bar; ⌘N/R etc. work; menu items disable (not hide) in read-only mode; Generate/Add sheets open from the menu.
- [ ] Read-only badge visible in read-only mode (toolbar item or overlay chip); toasts still appear (`.notificationOverlay` intact).
- [ ] Content scrolls under the glass bar with a scroll-edge fade in list screens (V3 row 7 proves no clipping).
- [ ] V1, V2, V3 (all rows), V4: `Divider()` check on AppShellView prints nothing.
- [ ] Visual: tab bar matches Finder/Mail vocabulary; selected tab uses system selection, not accent-painted custom chrome.
