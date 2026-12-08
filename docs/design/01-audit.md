# 01 — UI Audit: SSH Keys Manager vs Apple HIG (Liquid Glass readiness)

Audit date: 2026-12-08. Code state: branch `pr-9` @ `fe76ca6`. Every UI file was read in full; HIG citations come from the `apple-design` skill's guideline pages (`file.md › Heading`). Line numbers refer to the audited commit and will drift — locate findings by symbol name when they do.

Platform facts verified during the audit:

- Native macOS SwiftUI app, `SDKROOT = macosx`, `MACOSX_DEPLOYMENT_TARGET = 14.0`, Swift 5, Xcode 27.2 (macOS 27.2 SDK) installed locally.
- All Liquid Glass APIs — `glassEffect(_:in:)`, `GlassEffectContainer`, `glassEffectUnion`, `glassEffectID`, `GlassEffectTransition`, `.buttonStyle(.glass)`, `.buttonStyle(.glassProminent)`, AppKit `NSGlassEffectView` — are available from **macOS 26.0**. macOS 27 adds no new glass APIs (only toolbar/tab refinements) and drops Intel Macs.
- `UIDesignRequiresCompatibility` is ignored when building for macOS 27+, so the old-design escape hatch is gone: building with the Xcode 27 SDK adopts the refreshed Liquid Glass appearance automatically.
- `AccentColor.colorset` is empty — the app uses the user's system accent (keep).
- Grep facts: `.searchable` 0 · `NavigationSplitView` 0 · `.toolbar` 0 · `Commands` 0 · SwiftUI `.alert`/`confirmationDialog` 0 · context menus 0 · `accessibilityReduceTransparency`/`reduceMotion` branches 0 · fixed-size fonts 25 occurrences (17 in `Shared/`, 8 in `Features/`+`App/`) vs 47 semantic.

Severity: **Critical** = accessibility failure or platform break that confuses; **High** = real friction or looks foreign; **Medium** = suboptimal pattern; **Low** = polish.

---

## 1. View inventory by category

| # | Category | Views | Role |
| --- | --- | --- | --- |
| 1 | App shell | `SSH_Keys_ManagerApp`, `ContentView`, `AppShellView`, `AppTab`, `HeaderTabsView`, `SSHKeysMenuBarExtra` (StatusMenuController) | Window, custom tab header, status item |
| 2 | Navigation sidebars | `SSHKeysSidebar`, `SSHConfigSidebar`, `SectionHeader.AppSidebarPanel` | Per-area panel: search + list + primary action |
| 3 | Lists & rows | `SSHKeyList`, `SSHKeyRow`, `SSHConfigEntryList`, `SSHConfigRow` | Custom scroll lists with tap-to-select |
| 4 | Detail panes | `SSHKeyDetailView`, `SSHKeyDetailContent`, `SSHKeyMetadataCard`, `SSHKeyActionsView`, `SSHConfigDetailView`, `DetailTitle`, `DetailField`, `CopyableDetailValue`, `InfoCard` | InfoCard stacks of fields and actions |
| 5 | Sheets & forms | `SSHKeyNameEditorView`, `SSHKeyEditSheets`, `SSHKeyPassphraseViews` (Change/Add), `SSHKeyDeleteAndGenerateViews` (Delete/Generate), `SSHConfigDeleteHostView`, `SSHConfigHostEditorView` (Add/Edit) | Modal flows: rename, passphrase, delete, generate, host editor |
| 6 | Settings | `SettingsView` (894 lines) | Seven InfoCards with toggles, menu pickers, folder pickers |
| 7 | Shared controls | `AppButton` (+ styles), `AppPopupPicker`, `AppPopoverOptionButton`, `AppInlineButton`, `FormControls` (`AppFormMenuPicker/MenuButton/IconMenuButton/IconButton/PlainIconButton/TextField`), `SearchField`, `SortOrderMenu`, `ToolbarIcon` | Hand-drawn control library (~15 types) |
| 8 | Feedback | `EmptyStateView` (App/AppSidebar), `NotificationBanner` | Empty, loading, error, toast banner |
| 9 | System integration | `StatusMenuController` (NSMenu), `NSOpenPanel` uses in Settings, `NSAlert` in `PrivateKeyCopyConfirming` | Native islands |

---

## 2. Pattern catalog (what the app does today)

- **P1 — Hand-drawn chrome.** Every control paints its own background, border, shadow, hover and press states: `AppButtonStyle` (AppButton.swift:309-456), `AppFormMenuControlLabel` (FormControls.swift:246-314), `ToolbarIcon` (ToolbarIcon.swift:14-76), `HeaderTabSelectionBackground` (HeaderTabsView.swift:124-141). Nothing adopts system materials, so nothing adopts Liquid Glass.
- **P2 — Fixed point-size fonts in controls.** 25 occurrences of `.system(size:)` (17 in `Shared/`, 8 in `Features/`+`App/`) across controls vs 47 semantic styles elsewhere — two systems coexist.
- **P3 — Hand-mixed colors.** Light-mode card background `NSColor(calibratedRed: 0.965, 0.971, 0.980, 1)` (InfoCard.swift:55-69); 12 RGB values for banner backgrounds/borders (NotificationBanner.swift:74-106); footer heart `Color(red: 0.64, 0.12, 0.20)` (SettingsView.swift:46); orange tints in warnings (SettingsView.swift:888-891).
- **P4 — Tap-gesture interactivity.** Rows select via `.onTapGesture` (SSHKeyList.swift:31, SSHConfigEntryList.swift:45-47); `RevealPathLabel` is a `Text` with `onTapGesture` and a custom `NSCursor.pointingHand` (SectionHeader.swift:94-139). None of these are real controls: no keyboard focus, no Full Keyboard Access.
- **P5 — Custom popovers replicating menus.** `SortOrderMenu` (SortOrderMenu.swift:16-54), `SSHKeyFilterMenu` (SSHKeysSidebar.swift:91-151) — button → popover of custom rows with checkmarks, instead of `Menu`/`Picker`.
- **P6 — Primary actions at the bottom of sidebars.** "Generate New Key" and "Add Host Entry" sit in the sidebar panel footer (SSHKeysSidebar.swift:59-68, SSHConfigSidebar.swift:59-67).
- **P7 — Untargeted animation.** `repeatForever` reachability pulse (SSHConfigRow.swift:63-68), heartbeat footer (SettingsView.swift:78-102), hover/press scale-and-fade in every control. No `accessibilityReduceMotion` branch exists anywhere.
- **P8 — Missing platform structure.** No `Commands` (menu bar has zero app commands), no `Settings` scene (Settings is an in-window tab), no native toolbar, no native tab bar, no native `List`, no context menus, custom header bar over a solid `Divider` (AppShellView.swift:7-15).
- **P9 — Inconsistent confirmation idioms.** Delete flows use custom sheets; private-key copy confirm uses `NSAlert` (PrivateKeyCopyConfirming.swift:36-42).

---

## 3. Findings

### Critical

- **C1. Lists are not keyboard-accessible.** `SSHKeyList`/`SSHConfigEntryList` rows are `LazyVStack` + `onTapGesture` (SSHKeyList.swift:29-35, SSHConfigEntryList.swift:39-49); selection has no arrow-key navigation, no type-ahead, no Full Keyboard Access focus.
  Why: `accessibility.md › Mobility`: "Let people navigate and interact with the keyboard alone." Custom tap views are invisible to it.
  Fix: native `List(selection:)` (see phase 3).
- **C2. Unlabeled toggles in Settings.** `Toggle("", isOn: …).labelsHidden()` ×4 (SettingsView.swift:140, 183, 280, 355); the row title `Text` is not bound to the control, so VoiceOver reads an unlabeled switch.
  Why: `toggles.md › Best practices`: "Identify what the toggle controls"; `accessibility.md › Vision`: "Describe the interface and content for VoiceOver."
  Fix: `Toggle(rowTitle, isOn:)` with label + `.help`, phase 5.
- **C3. Hit targets below the desktop minimum.** `AppFormPlainIconButton` frames its content at 18×18 (FormControls.swift:207-209); the host editor's move controls live in a 12pt-wide column (SSHConfigHostEditorView.swift:382, 403).
  Why: `liquid-glass.md › Review checklist` item 7: desktop default 28×28, minimum 20×20; `accessibility.md › Mobility`.
  Fix: phase 1 metric bump (min 20×20 enforced in `AppControlMetrics`), phase 4 row redesign.

### High

- **H1. Zero Liquid Glass adoption; hand-drawn chrome everywhere (P1).** ~15 control types draw macOS-14-style bevels, borders, shadows and hover fills by hand.
  Why: `liquid-glass.md › Where the material belongs`: standard components pick the material up automatically; hand-drawn chrome blocks it. `windows.md › Best practices`: custom implementations must replicate every system state themselves.
  Fix: keep wrapper APIs, swap internals to system styles (phase 1-5).
- **H2. No menu bar commands at all.** No `Commands` in the app; nothing the UI can do is reachable from the menu bar.
  Why: `the-menu-bar.md › App-specific menus`: "Excluding commands from the menu bar — even infrequently used or advanced commands — risks making them difficult for everyone to find"; `toolbars.md › Desktop (macOS)`: every toolbar item must also exist as a menu bar command.
  Fix: phase 2 adds `Commands` (Keys/Config menus) and continues in phase 6 with context-menu parity.
- **H3. Settings is a tab inside the main window, not a Settings window.** `AppTab.settings` renders `SettingsView` in the window body (AppShellView.swift:29-30); no ⌘, access.
  Why: `settings.md › Desktop (macOS)`: the App menu's Settings item opens the custom settings window; `the-menu-bar.md › App menu`.
  Fix: phase 5 — `Settings` scene, single pane "SSH Keys Manager Settings".
- **H4. Custom header tab bar replaces the native functional layer.** `HeaderTabsView` (153 lines) draws a segmented container, fixed 152pt tabs, matched-geometry accent selection; content never scrolls beneath it; a solid `Divider` separates it from content (AppShellView.swift:10).
  Why: `liquid-glass.md › Review checklist` item 6: content should fade/blur into the bar via a scroll edge effect, "no solid or semi-opaque background color is painted beneath the bar"; `segmented-controls.md › Desktop (macOS)`: a tab view — not a segmented control — switches main-window views; `toolbars.md › Desktop (macOS)`.
  Fix: phase 2 — native `TabView` top tabs; phase 3 — `NavigationSplitView` + `.searchable`/toolbar give the glass bar real content to float over.
- **H5. Sidebars are opaque cards; primaries at their bottom edge (P6).**
  Why: `sidebars.md › Best practices`: sidebars float in the Liquid Glass layer and content should extend beneath; `sidebars.md › Desktop (macOS)`: "Avoid putting critical information or actions at the bottom of a sidebar" — a window's bottom edge is often hidden.
  Fix: phase 3 — `NavigationSplitView`, primary actions move to toolbar trailing.
- **H6. Search is a custom field inside the sidebar panel.** `SearchField` draws its own magnifier, clear button, background and border (SearchField.swift:10-43). The struct's default placeholder is generic ("Search…"); call sites already pass target-named placeholders (SSHKeysSidebar.swift:48, SSHConfigSidebar.swift:46) — the real gaps are the hand-drawn chrome and the placement.
  Why: `search-fields.md › Tablet and desktop (macOS)`: put the search field at the trailing side of the toolbar for split views, and "Use placeholder text to tell people what they can search for."
  Fix: phase 3 — `.searchable` in the toolbar; placeholders name the target ("Search keys", "Search hosts").
- **H7. Accent color on labels, not backgrounds.** `AppInlineButton` colors the label with the accent (AppButton.swift:166-180); `KeyRowIcon`/`ConfigRowIcon` tint non-selected row icons with the accent (SSHKeyRow.swift:48, SSHConfigRow.swift:139).
  Why: `liquid-glass.md › Color on glass`: "To emphasize a primary action, color the background rather than the symbol or label"; `color.md › Liquid Glass color`.
  Fix: phase 1 (inline buttons → `.link` style), phase 3 (row icons follow system selection styling — fill in `.secondary`/white, not accent).
- **H8. Hand-mixed colors (P3) fight appearance changes and Increase Contrast.**
  Why: `color.md › System colors`: "Never hard-code system color values"; `dark-mode.md › Dark Mode colors`: custom colors must adapt via asset sets; `accessibility.md › Vision`: system colors adapt to Increase Contrast automatically, hand-mixed ones don't.
  Fix: phase 1 — semantic replacements (`.quaternary` fills, system status colors); banner recolor in phase 6.
- **H9. Infinite/unconditional animation (P7).** Reachability dot pulses `repeatForever` (SSHConfigRow.swift:63-68); heartbeat footer animates on appear (SettingsView.swift:78-102); every control animates hover/press with fixed durations.
  Why: `motion.md › Providing feedback`: "add no motion of your own to frequent UI interactions"; `accessibility.md › Cognitive`: with Reduce Motion on, cut automatic and repetitive animation.
  Fix: phases 3/6 — gate with `@Environment(\.accessibilityReduceMotion)`, replace custom pulse with `.symbolEffect(.pulse)` on the status glyph while checking.

### Medium

- **M1. Placeholder-only field labels in sheets.** `AppFormTextField("Key file name", …)` uses the title only as placeholder; once text is typed, no label remains.
  Why: `text-fields.md › Best practices`: "Placeholder text vanishes on typing — also provide a separate persistent label naming the field."
  Fix: phase 4 — persistent labels (visible label or `LabeledContent`), placeholder hints format.
- **M2. Custom pop-up buttons in forms (P5).** `AppFormMenuPicker`, `AppPopupPicker`, `AppFormMenuButton` hand-draw chevron/label chrome (FormControls.swift:246-314, AppButton.swift:192-287).
  Why: `pop-up-buttons.md › Best practices`: pop-up buttons are the system control for a flat list of mutually exclusive options; the system draws the chrome and the menu.
  Fix: phase 1 — internals become `Picker` with `.pickerStyle(.menu)` / `Menu` labels (API preserved).
- **M3. Notification banner: opaque hand-tinted capsule, auto-dismisses in 2.5 s, hit-testing disabled.**
  Why: floats over content = functional layer → `liquid-glass.md › The two layers`; `accessibility.md › Cognitive`: "Minimize time-boxed, auto-dismissing views and controls; dismiss through explicit action."
  Fix: phase 6 — `glassEffect` capsule, semantic status colors, tap-to-dismiss, pause auto-dismiss on hover.
- **M4. Destructive confirmations: mixed idioms and Return-defaults (P9).** Delete sheets put a red-tinted destructive button on Return (`keyboardShortcut(.defaultAction)`, SSHKeyDeleteAndGenerateViews.swift:49-50); private-key copy uses `NSAlert`.
  Why: `alerts.md › Buttons`: "Use the destructive style to identify a button that performs a destructive action people didn't deliberately choose" — deliberate deletes stay normal; "never make Cancel the default"; keep one idiom per role.
  Fix: phase 4 — deliberate-delete buttons lose the red tint and keep the default slot; accidental-destruction (private key copy) keeps the warning alert.
- **M5. Fixed metric fonts in controls (P2).**
  Why: `typography.md › Using system fonts`: prefer built-in text styles and dynamic variants (`controlContentFont`, `labelFont`, `menuFont` on macOS) so weight and size track the system; fixed 13pt only matches one configuration.
  Fix: phases 1-6 — map to semantic styles/control fonts.
- **M6. Read-only and status badges convey state with color+icon but sit in the chrome layer; window title is empty.**
  Why: `toolbars.md › Titles`: give each window a useful title; `windows.md › Best practices`.
  Fix: phase 2 — window title from the tab; badges remain content-layer chips (color + icon + text, which satisfies `color.md › Inclusive color`).
- **M7. Status item is installed unconditionally.**
  Why: `the-menu-bar.md › Menu bar extras`: "Let people — not your app — decide whether to put your menu bar extra in the menu bar."
  Fix: phase 5 — "Show menu bar item" setting (default on, preserves current behavior).
- **M8. Empty states are solid but the detail empty-state switch duplicates three identical branches (SSHKeysView.swift:94-113).**
  Why: `writing.md › Best practices` (empty states guide to the next action) is satisfied; duplication is a maintainability defect only.
  Fix: collapse in phase 3.

### Low

- **L1.** `Divider()` + `GeometryReader` scaffolding and `.scrollBounceBehavior(.always)` on short lists — replace with native `List` behavior (phase 3).
- **L2.** Sheet fixed widths (420/460/480/660) are reasonable defaults and stay per `sheets.md › Desktop (macOS)`: "Present a sheet in a reasonable default size."
- **L3.** `NSOpenPanel`/`NSStatusItem` uses are correct native patterns — keep.
- **L4.** Footer "Vibecoded with ❤" — keep the voice, recolor heart semantically, gate the beat with Reduce Motion (phase 6).

---

## 4. What works — keep through migration

1. **Layer discipline already correct:** content surfaces (InfoCard, rows, fields) never imitate glass. Keep that; only the floating layer changes.
2. **Sheet anatomy:** one sheet at a time, Cancel + action, `.cancelAction`/`.defaultAction` shortcuts, reasonable fixed sizes, async busy state with spinner + disabled controls (`SSHKeyNameEditorView`, `GenerateSSHKeyView`).
3. **Dynamic validation:** inline errors at the field, live filename-collision suggestion with a one-tap fix (GenerateSSHKeyView.swift:149-162) is genuinely good and stays.
4. **Status communication:** reachability dot pairs color with help text and an accessibility label (SSHConfigRow.swift:77-108); `ExternalToolStatusBadge` is icon + text + color, never color alone.
5. **System integration islands:** `NSStatusItem` menu (template image, native menu), `NSOpenPanel`, `NSAlert` for private-key copy confirm.
6. **Typography where semantic:** DetailTitle/SectionHeader/rows use `.largeTitle/.title3/.headline/.caption` with `.secondary` foregrounds — these carry over untouched.
7. **Help-tooltips on nearly every control** — keep and standardize wording.
