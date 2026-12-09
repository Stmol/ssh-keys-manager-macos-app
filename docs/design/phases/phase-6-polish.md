# Phase 6 — Polish: banner, motion, parity sweep, release readiness

Goal: close the remaining audit findings, make the one custom glass surface, sweep motion and color regressions, refresh repo docs, and pass release verification.

Depends on: phases 1–5.
Design refs: [02-design-system.md](../02-design-system.md) §5 (glass), §7 (motion). Audit: M3, H9 (remainder), H8 (remainder), M5 (font tail), L4; verification [03-verification.md](../03-verification.md) V5.

## Tasks

1. **Notification banner → Liquid Glass.** `NotificationBannerView` (NotificationBanner.swift:43-107): replace the hand-tinted capsule + border + shadow with `glassEffect(.regular, in: .capsule)` (the app's single custom glass surface). Icon keeps the system status color (`.green/.orange/.red`); label is `.primary` monochrome; delete the 12 hand-mixed RGB values (lines 74-106). Transition: keep spring; with `accessibilityReduceMotion` switch to opacity-only.
2. **Banner behavior.** Enable hit testing; click dismisses; hovering pauses the 2.5 s auto-dismiss (pause timer on `onHover`); auto-dismiss duration stays 2.5 s after pointer leaves (`accessibility.md › Cognitive`: dismiss through explicit action is now possible).
3. **Motion sweep.** Every remaining custom animation gates on `@Environment(\.accessibilityReduceMotion)`: banner transitions, host-editor reorder spring, footer heartbeat (single beat on appear; heart recolored to system `.pink`, SettingsView.swift:46). Remove hover/fade animations that survived phase 1 in feature files.
4. **Font sweep.** Delete the remaining `.system(size:)` across the whole tree — `Shared/Feedback/` (banner 17/14pt → `.body`/`.callout`, empty-state 28pt glyph → `.largeTitle`), `Features/` and `App/` (e.g. SettingsView.swift:850/877/882 → semantic styles). Icons may set weight, not size, unless a symbol variant requires it.
5. **Command parity sweep.** Build the parity table: every context-menu item ↔ menu bar command ↔ in-view action. Fill gaps found (e.g., Copy Fingerprint context menu needs a Keys-menu counterpart or an explicit decision that the detail view hosts it — record in PR).
6. **Repo docs.** Refresh `assets/screenshots/*` from the new UI (keys tab, config tab, settings window, a sheet); update README feature copy: Settings via ⌘,, menu bar commands, macOS 26.0 requirement. Add a note to the Download section that macOS 26+ is required.
7. **Release readiness.** Run V5 in full (Release build, DMG smoke, Accessibility Inspector audit on both windows, both appearances).
8. **Deferred from phase 2 (owner decision 2026-12-08): ⌘N/⌘R area semantics.** Two agent rounds closed probes green but failed the owner's real-app review; the third round's fixes were also rejected, so the owner deferred this to after the main run. Spec (behavior is the contract):
   - ⌘R refreshes the ACTIVE area: Keys tab → `model.loadKeys()`, Config tab → `model.loadConfig()`. Always enabled (read-only-safe).
   - ⌘N is "New" for the ACTIVE area: Keys tab → Generate New Key sheet (ALLOWED in read-only — new file creation, `requiresWriteAccess: false`); Config tab → Add Host Entry sheet (BLOCKED in read-only — config write is `requiresWriteAccess: true`: shortcut inert, menu item disabled). Never switches tabs; sheets stay at the `AppShellView` root.
   - Menu states live: Generate New Key… never disabled by read-only; Add Host Entry… disabled in read-only; correct in closed AND open menus after toggling read-only from the settings window (different scene).
   - Known traps from the failed rounds: custom `CommandMenu` shortcuts don't dispatch until the menu has been opened once (hence the `KeysShortcutRouter` NSEvent local monitor); closed-menu `.disabled()` items are inert until first open (hence `ReadOnlyMenuValidation`). Any replacement must handle both.
   - **Verification for this task: the OWNER's manual test on their own Xcode build is the gate.** Implement, push, have the owner run the exact path (fresh launch → Config tab ⌘N/⌘R → settings ⌘, read-only ON → Keys ⌘N opens Generate, Config ⌘N inert). Runtime probes are supporting evidence only; three rounds of green probes were wrong.

9. **Pre-merge review backlog (caveman-review of PR #14, 2026-12-09 — the 🟡 Config `enforcedVisibility` and the `sidebarToggle` alignment were fixed before merge; the rest deferred here, all non-blocking).**
   - ❓ Replace the `SidebarCollapseGuard` attachment-signature heuristic (`"\(window != nil)-\(subviews.count)"`) with an observed attach event (`viewDidMoveToWindow` / `didAddSubview`) if one exists; the native-rect invalidation currently rides on the polling signature compare.
   - Re-check the 0.25s reassert-timer cost with BOTH windows open (settings + main) — the "negligible" measurement predates multi-window.
   - `SectionHeader.swift` now hosts `RevealPathButton` + `SidebarSearchField`; rename to `SidebarComponents.swift` or split.
   - `RevealPathButton`: `.accessibilityLabel(helpText)` hides the path from VoiceOver — keep the path as the label, move the action hint to `accessibilityValue`.
   - `SSHConfigRow.indicatorColor`: `.green/.red/.orange` fixed tokens for status — consider semantic status colors for increased-contrast.
   - Extract `SidebarCollapseGuard` + `DividerCursorView` out of `SSH_Keys_ManagerApp.swift` (774 lines, 5 private classes).
   - Unit-test the width-mode logic (`sidebarToolbarWideMinimumWidth` = 280) to freeze the threshold.
   - Decide the screenshots policy once (docs/design/screenshots/* riding into master) and apply it to all phases — keep as docs, or strip post-merge.

## Round 3 (2026-12-09) — startup guarantees (owner /hunt with fix authorization: "at app start — even at FIRST launch — the full toolbar must always be visible")

Root causes, both proven live with instrumented launches (`/tmp/phase6/diag3.txt`):

1. **Sidebar pin below ideal.** The SwiftUI bridge creates the sidebar `NSSplitViewItem` with `minimumThickness = 140`, `maximumThickness = -1` — the declared `navigationSplitViewColumnWidth(min: 200, ideal: 320, max: 480)` never reaches the AppKit item, and the guard's minimum-thickness write only constrains future resizes, never re-lays the column. First offscreen layout pins the column at 144 (round-2 build saved 144; pre-fix relaunches saved 200 = the clamp), `GeometryReader` writes `keysSidebarWidth < 280` and the toolbar opens in the "..." pull-down mode. Fix: `AppModel.sidebarIdealColumnWidth = 320` is the single token for both areas' declared ideal, and `SidebarCollapseGuard.apply()` heals the divider to the ideal on window-attached trees — always below the 200pt minimum (never a legal user state), and during the 3 s launch window also in [200, 280) (a stale pre-fix saved width or an unsettled restore; the window closes as soon as any tree lands >= 280, so mid-session drags are never fought).
2. **Startup window lifecycle owned by the window server, not the app.** The owner has NSQuitAlwaysKeepsWindows ("Close windows when quitting") ON. Measured: the window server snapshots open windows and re-opens them at the next launch **below SwiftUI's scene bookkeeping** — the settings window resurrects at launch whenever it was open at quit (and no app-side flag stops it: `isRestorable = false`, `.defaultLaunchBehavior(.suppressed)`, `NSWindow.close()` — even with the delegate detached — and `dismissWindow(id:)` all fail or no-op on the resurrected window; only `orderOut` reaches it), and a launch killed mid-restoration wedges the pending restore so the app relaunches **with no window at all** (Dock reopen cannot create one). Fixes, layered:
   - Root: `AppDelegate.init()` writes `NSQuitAlwaysKeepsWindows = false` into the app's own defaults domain — it overrides the global preference for this app only, so the window server never snapshots: relaunches are deterministic, the settings window cannot resurrect, the wedge cannot form. Frame persistence is unaffected (it rides the NSWindow frame autosave, `configureMainWindow` → "NSWindow Frame MainWindow", fresh launches sized to the design 960x660 centered).
   - Scene intent: `.defaultLaunchBehavior(.presented)` on the main window, `.suppressed` on the settings window.
   - Safety net: `guaranteeWindowsAtLaunch()` (scheduled at +2 s and +8 s, idempotent) presents the main window via `openWindow(id: "AppWindow")` — captured at menu-bar build time into `AppScenePresenter`, measured working even under a wedged restore — hides an unrequested resurrected settings window, and shows a hidden main window. `presentAppWindow` (Dock reopen / menu-bar Show App) creates the main window when none exists.
   - Known one-launch transition: the first launch of this version inherits the stale pre-fix snapshot; the resurrected settings window is `orderOut`-hidden on the app side (the server-side surface may persist that one launch). From the next quit on, no snapshot exists.

Verified live (CG frames + defaults + key events; AX window queries are unreliable on the test machine this session — see PR disclosures): first-launch sim (all geometry keys deleted) opens 960x712 AppKit (design 960x660 content + chrome) centered with sidebar 320; relaunch restores the saved frame and 320 sidebar; a stale 200pt saved split heals to 320; kill-mid-restore relaunches recover with the main window within ~3 s; no settings resurrection after a quit with settings open; ⌘1/⌘2 tab switches verified.

## Round 2 (2026-12-09) — single-window decision (owner, after a /hunt on the round-1 build)

A second window (created via File > New Window, which the round-1 fix d02f384 enabled for the first time) constructs its split/toolbar while layout is unsettled: the new window's sidebar was born pinned at 143pt (below the 200pt minimum the `SidebarCollapseGuard` enforces; the guard never corrected it) and its Generate button landed in the system toolbar overflow control ("»"). Additionally `AppModel.keysSidebarWidth` is one shared field, so a sidebar resize in one window rebuilt the other window's toolbar. The owner decided the app is single-window: **the ability to create new windows is removed entirely** — the `NewWindowCommands` group and the File > New Window item are gone (the `.newItem` system slot is replaced with an empty group so SwiftUI does not re-install the default), the round-1 "fix" d02f384 is superseded (the explicit `WindowGroup(id: "AppWindow")` stays only for NSWindow autosave stability), and the multi-window races are closed by construction. Verified live: no `more toolbar items` overflow control in ordinary single-window use across the tab/sidebar-width/window-width/read-only matrix, and the ⌘N/⌘R area semantics unchanged.

## Acceptance

- [ ] Banner renders as glass in both appearances, under Reduce Transparency (opaque fallback), and remains legible over the key list and detail (V3 rows 1, 3, 6).
- [ ] V4 greps all clean across the whole app.
- [ ] Parity table committed in the PR with no unexplained gaps.
- [ ] README shows the new UI and the macOS 26+ requirement.
- [ ] V5 signed off in the PR description.
