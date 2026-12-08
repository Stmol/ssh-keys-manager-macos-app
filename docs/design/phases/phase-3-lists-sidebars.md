# Phase 3 — Lists, sidebars, search: NavigationSplitView + List

Goal: both areas become a native split view with a real `List` — system selection, keyboard navigation, toolbar search, native sort/filter menus, primary actions out of the sidebar bottom.

Depends on: phase 2.
Design refs: [02-design-system.md](../02-design-system.md) §1, §5, §9. Audit: C1, H2 (menu↔context parity), H5, H6, H9 (pulse), M8, L1.

## Tasks

1. **Split view.** `SSHKeysView` and `SSHConfigView`: replace `HStack { Sidebar; Divider(); Detail }` with `NavigationSplitView` (sidebar column ~320pt ideal, detail flexible). Sidebar visibility toggle comes free with the system sidebar command (`sidebars.md › Best practices`).
2. **Lists.** Convert `SSHKeyList`/`SSHConfigEntryList` from `ScrollView`+`LazyVStack`+`onTapGesture` to `List(selection: $selectedID)` with `.listStyle(.sidebar)`. Rows keep their content (icon, headline, caption, badges) but lose the custom hover/selection fills and `clipShape` chrome — the system paints selection (`SSHKeyRow.swift:18-38`, `SSHConfigRow.swift:25-45`). Row icons: `.secondary` foreground (not accent) on unselected rows; system handles selected rows (audit H7).
   - Empty/loading/error states stay as the List's background content.
   - Collapse the duplicated "Select a Key" empty-state branches (`SSHKeysView.swift:94-113`).
3. **Search.** Delete `SearchField` from the sidebar panel; attach `.searchable(text:)` with trailing toolbar placement per area (`search-fields.md › Tablet and desktop (macOS)`). Placeholders name the target: "Search keys", "Search hosts". Delete the `SearchField.swift` file once no call sites remain (Settings' subfolder sheet keeps using it until phase 5 converts that sheet too — if phase 5 has not run yet, keep the file).
4. **Sort/filter as menus.** Replace `SortOrderMenu` + popover and `SSHKeyFilterMenu` + popover with toolbar `Menu` items containing a `Picker` (native checkmarks; audit P5). Delete `AppPopoverOptionButton` and `SortOrderOptionsPopover`, `SSHKeyFilterPopover` when unused. — *Landed early in the phase 1 PR (glass popover regressions): both are native `Menu`s with `Toggle` items, `AppPopoverOptionButton` is deleted. Verify only.* Placement follows task 5: attached to the sidebar column, rendering above the sidebar.
5. **Area actions above the sidebar (owner decision 2026-12-09).** All area actions — sort/filter menus, refresh, reachability, and the primary "Generate New Key" / "Add Host Entry" — attach to the SIDEBAR column of the `NavigationSplitView` so they render in the leading section of the window toolbar directly ABOVE the sidebar (Notes/Mail pattern), never in the trailing cluster over the detail pane. All of them are small, quiet, icon-only controls — NO `.glassProminent`, no prominent blue fill (owner: "все маленькие", like the Rex app's small glass circles). The primary action keeps its `.help` text and the menu-bar counterpart from phase 2; the sidebar footer stays gone.
6. **Sidebar header.** Keep the count title + reveal-path control at the top of the sidebar as content: `RevealPathLabel` becomes a real `Button` (borderless, `.help`, keyboard-focusable — audit P4), the `AppSidebarPanel` card chrome is deleted (the system sidebar provides the surface).
7. **Status indicator.** `ConfigHostReachabilityIndicator` keeps color + help + a11y label; replace the plain `Circle()` (SSHConfigRow.swift:55) with a symbol-based indicator (e.g. `Image(systemName: "circle.fill")`) and use `.symbolEffect(.pulse)` on it only while `status == .checking`, gated by `@Environment(\.accessibilityReduceMotion)` — static glyph when reduced (audit H9).
8. **Row context menus.** Add `.contextMenu` to both row types: Copy Public Key / Copy Private Key / Copy Fingerprint (keys), Rename…, Duplicate…, Reveal in Finder, Delete… (destructive, last) — presenting the model-owned sheets hoisted in phase 2. Every item must also exist in the menu bar or the detail view (`context-menus.md › Best practices`) — phase 2 menus + detail actions cover them; the Delete/Rename/Duplicate flows open the same sheets as the detail buttons.
9. **Read-only gating of destructive entry points (owner decision 2026-12-08).** Verified product semantics: read-only blocks modifications of EXISTING files (`rename/delete key`, `edit comment`, `change passphrase`, `add/delete/modify config hosts` — all write-gated in `WorkspaceMutationRunner`) but ALLOWS creating new files (`generateKey`, `duplicateSelectedKey` → `requiresWriteAccess: false`). Task: every entry point to a blocked mutation — Rename…, Delete…, Edit Comment, Change Passphrase buttons in the detail view, Delete in context menus, the Add Host Entry toolbar button — disables (never hides) while `isReadOnlyModeEnabled`, with a `.help` hint ("Unavailable in read-only mode"); keep the model guard + toast as the safety net. Generate New Key, Duplicate, Copy*, Reveal, search/sort/filter stay enabled in read-only. Same state in menus, toolbar buttons, context menus, and detail buttons — one truth, no dead-ends.
10. **Cleanup.** Remove `GeometryReader` (SSHConfigEntryList.swift:33), `.scrollBounceBehavior(.always)`, `.scrollContentBackground(.hidden)`.

## Acceptance

- [ ] Arrow keys move selection in both lists; type-ahead selects; rows focus in Full Keyboard Access (V3 row 8).
- [ ] Search field sits in the trailing toolbar; filtering is live; placeholder names the target.
- [ ] Sort and filter are native menus with checkmarks; no custom popovers remain (grep `popover(isPresented` → only legitimate ones, none in sidebars).
- [ ] No bottom-of-sidebar primary actions; scroll edge effect visible when scrolling under the toolbar.
- [ ] Area actions (sort/filter, refresh, reachability, primary) sit above the sidebar in the leading toolbar section — none hang over the detail pane; all small icon-only controls, no `.glassProminent` fill (owner visual pass 2026-12-09).
- [ ] `repeatForever` either gone or reduce-motion gated (V4).
- [ ] V1, V2, V3 (all rows), V4 clean (`onTapGesture` → nothing interactive).
