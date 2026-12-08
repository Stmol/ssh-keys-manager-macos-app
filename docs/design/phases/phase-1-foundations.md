# Phase 1 — Foundations: target, tokens, control internals

Goal: the app runs on macOS 26.0+, the shared control library renders through system styles (and therefore Liquid Glass), and every hand-mixed color in the shared layer is semantic.

Depends on: nothing (first phase).
Design refs: [02-design-system.md](../02-design-system.md) §3 metrics, §4 color, §6 component spec. Audit: H1, H7, H8, C3, M2, M5.

## Tasks

1. **Deployment target.** In `SSH Keys Manager.xcodeproj/project.pbxproj` set `MACOSX_DEPLOYMENT_TARGET = 26.0` in every configuration. No `#available` gating is needed for glass APIs after this point; do not add any.
2. **Metrics.** Rework `AppControlMetrics` (Shared/Controls/AppButton.swift:67-73): drop `buttonHeight` as a fixed frame (system styles size themselves), keep `iconButtonSize = 28`, add `minHitSize = 20` enforcement for icon buttons, delete `iconButtonCornerRadius` (system draws).
3. **AppButton internals.** Keep the public API (`title`, `systemImage`, `tone`, `expands`, `action`).
   - `.secondary` → plain `Button` with default style; delete `AppButtonStyle`, `isHovered`, `onHover`, scale/opacity/shadow/border logic (AppButton.swift:309-456 goes away).
   - `.primary` → `.buttonStyle(.glassProminent)`. Exactly one per view at call sites is checked in review, not code.
   - `.destructive` → keep `Button(role: .destructive)`; default style (red comes from role); in sheets keep `.keyboardShortcut(.defaultAction)` only where the flow is a deliberate delete (see phase 4 for the styling nuance).
   - Label: `Label(title, systemImage:)` — symbol + title, **no explicit `.font`** (system styles size themselves).
4. **AppInlineButton** → `.buttonStyle(.link)`; delete the accent-capsule chrome (AppButton.swift:140-181).
5. **Pop-up controls.** `AppPopupPicker` and `AppFormMenuPicker`: keep initializers, render `Picker` with `.pickerStyle(.menu)`; delete `AppFormMenuControlLabel`, `AppFormIconControlLabel`, `AppFormIconMenuControlLabel` (FormControls.swift:246-411) and the manual chevron/hover/border painting. `AppFormMenuButton`/`AppFormIconMenuButton` → `Menu { items } label: { … }` (pull-down pattern, ≥3 items is already true).
6. **AppFormTextField** → default-style `TextField`/`SecureField` (delete custom background/border/focus ring, FormControls.swift:433-473). Do not add labels yet — call sites are phase 4.
7. **Icon buttons.** `AppFormIconButton`, `AppFormPlainIconButton`, `ToolbarIcon`, `SidebarRefreshButton`, `SidebarHostCheckButton`, and `CopyableDetailValue` (its 12pt icon font and `AppToolbarButtonStyle` usage go too, CopyableDetailValue.swift:45-53): render as borderless buttons with `Label`-based accessibility (icon + hidden title), minimum 20pt hit (fix the 18×18 in FormControls.swift:207-209; the 12pt column usage is fixed in phase 4). Delete `AppToolbarButtonStyle` **usage from the files this phase touches** (`AppButton.swift`, `CopyableDetailValue.swift`, `SectionHeader.swift`, `SortOrderMenu.swift`, `FormControls.swift`) — the struct itself survives for `HeaderTabsView` and sidebar call sites until phase 3 deletes it.
8. **Surfaces.** `SecondarySurfaceBackground` (InfoCard.swift:34-69) → `.background(.quaternary)` + `.quaternary` stroke; delete the calibrated-RGB light color. `InfoCard` API unchanged.
9. **Fonts.** Remove all `.font(.system(size:…))` from the files this phase touches (17 of the 25 fixed-size fonts live in `Shared/`; the remainder — banner, empty state, settings — are swept in phase 6).

## Out of scope

`SortOrderMenu`/`SSHKeyFilterMenu` popovers, lists, sidebars, header tabs (phases 2–3); sheet call-site label changes (phase 4); settings content (phase 5); banner (phase 6).

## Acceptance

- [ ] App builds and runs on macOS 26+; system buttons/prominent buttons show Liquid Glass.
- [ ] No custom ButtonStyle *usage* remains in the files this phase touches (`AppToolbarButtonStyle` struct kept for phase 2/3 call sites, marked deprecated); grep `AppToolbarButtonStyle` in `Shared/Controls` → nothing.
- [ ] `AppFormMenuPicker` etc. open native menus with checkmarks.
- [ ] V1 build, V2 tests, V3 rows 1–6 and 10 on a sheet + settings controls, V4 clean for touched files (allow-list until phase 6: `NotificationBanner.swift`, `EmptyStateView.swift`).
- [ ] Visual: buttons match System Settings / Finder vocabulary; no double-borders or leftover hover fills.
