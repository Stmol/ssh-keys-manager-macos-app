# SSH Keys Manager — Liquid Glass Migration Plan

Task: refresh the app's pre-Liquid Glass UI to Apple's current design language and align it with the macOS HIG. Plan produced 2026-12-08 from a full code audit (all 40 UI files) against the `apple-design` and `swiftui-liquid-glass` skills; strategic decisions settled with the product owner in two interview rounds.

## Locked decisions

| Decision | Choice |
| --- | --- |
| Minimum macOS | **26.0** (built with the Xcode 27 SDK → refreshed glass on 27 automatically; no `#available` branches needed) |
| Depth | **Full platform alignment** (Liquid Glass + menu bar, Settings window, native lists, context menus) |
| Component library | **Keep APIs, swap internals** to system styles |
| Accent color | **System accent** (AccentColor asset stays empty) |
| Acceptance per phase | **Build + unit tests + HIG checklist** ([03-verification.md](03-verification.md)) |
| Execution | **6 phases, one branch + PR each**, run by agents one phase per session |

## Document map (reading order)

1. [01-audit.md](01-audit.md) — inventory of all views, pattern catalog, every HIG mismatch with severity + citations (C/H/M/L ids referenced by phases).
2. [02-design-system.md](02-design-system.md) — the target system: two layers, tokens, component-by-component spec, motion and accessibility rules.
3. [03-verification.md](03-verification.md) — V1 build, V2 tests, V3 runtime HIG checklist, V4 static guards, V5 release readiness, PR report format.
4. Phases, in order, one PR each:
   - [phases/phase-1-foundations.md](phases/phase-1-foundations.md) — deployment target 26.0, metrics, AppButton/picker/field internals, semantic surfaces
   - [phases/phase-2-app-shell.md](phases/phase-2-app-shell.md) — native TabView, menu bar commands, window chrome
   - [phases/phase-3-lists-sidebars.md](phases/phase-3-lists-sidebars.md) — NavigationSplitView, native Lists, toolbar search/sort/filter, context menus
   - [phases/phase-4-sheets-forms.md](phases/phase-4-sheets-forms.md) — persistent labels, deliberate-delete styling, form rows
   - [phases/phase-5-settings-window.md](phases/phase-5-settings-window.md) — Settings scene, labeled toggles, status-item toggle
   - [phases/phase-6-polish.md](phases/phase-6-polish.md) — glass banner, motion sweep, parity, docs, V5

   **Execution order (owner decision 2026-12-08): 1 → 5 → 2 → 3 → 4 → 6.** The settings window moved ahead of the shell phases: the owner wants the canonical system settings look (Settings scene + system Form rows, custom cards removed) verified first. Phase files keep their numbering.

   **Deferred to phase 6 (owner decision 2026-12-08):** the ⌘N/⌘R area-aware semantics in the main window (spec in [phase-6-polish.md](phases/phase-6-polish.md)). Phase 2 shipped the shell, menus, badge, and working shortcuts; the area semantics failed owner review twice and is fixed once, interactively, after the main run.

## Agent protocol (how to run a phase)

1. One phase per agent session. **Base:** first merge `pr-9` into `master` (its commits contain the audited code), settle the uncommitted `project.pbxproj` version bump, and land the plan itself there in a single `docs: add Liquid Glass migration plan` commit (include `docs/design/`; include `.agents/` + `skills-lock.json` if you want the skills available on phase branches). All line numbers in these docs refer to `fe76ca6` (pr-9 HEAD) and may drift after that merge — locate code by symbol name. Branch `vibe/phase-<n>-<slug>` from that updated `master`. Work only the phase's task list; anything adjacent you must touch goes into the PR description with a reason.
2. Before coding, re-read: this README, the phase file, 02-design-system.md (§refs named by the phase), and the audit ids the phase lists. Read the actual source files before editing them; line numbers in the docs refer to commit `fe76ca6` and may have drifted.
3. Verify with [03-verification.md](03-verification.md): V1 + V2 + V3 + V4 are the phase's definition of done; the PR description uses the report format from the verification doc.
4. Commit messages: Conventional Commits (`feat(ui): …`, `fix(a11y): …`); one commit per logical unit is fine within the phase.
5. Never: add `#available(macOS 26…)` gates (floor is 26.0), paint backgrounds under system bars, apply `glassEffect` to content-layer views, hardcode color values, add fixed-size fonts, shrink a hit target below 20pt, or introduce an animation without a `reduceMotion` gate.
6. Deleting a Swift file means also removing its `project.pbxproj` entries (PBXBuildFile, PBXFileReference, group, and Sources build phase) — this project uses explicit file references, and xcodebuild fails on dangling references.

## Progress

| Phase | Status | PR |
| --- | --- | --- |
| 1 Foundations | merged | [#10](https://github.com/Stmol/ssh-keys-manager-macos-app/pull/10) |
| 2 App shell | merged | [#13](https://github.com/Stmol/ssh-keys-manager-macos-app/pull/13) |
| 3 Lists & sidebars | merged | [#14](https://github.com/Stmol/ssh-keys-manager-macos-app/pull/14) |
| 4 Sheets & forms | merged | [#15](https://github.com/Stmol/ssh-keys-manager-macos-app/pull/15) |
| 5 Settings window | merged | [#12](https://github.com/Stmol/ssh-keys-manager-macos-app/pull/12) |
| 6 Polish & release | merged | [#16](https://github.com/Stmol/ssh-keys-manager-macos-app/pull/16) |

Update this table when a phase PR merges.

## Key constraint reminders (why, in one line each)

- Glass lives only on the floating functional layer; cards/rows/backgrounds stay opaque (`materials.md › Liquid Glass`).
- Standard components pick Liquid Glass up automatically — prefer deleting custom chrome over tuning it (`liquid-glass.md › SwiftUI, UIKit, and AppKit`).
- Desktop hit targets: 28pt default, 20pt minimum (`liquid-glass.md › Review checklist` item 7).
- One prominent action per view; accent paints backgrounds, not labels (`color.md › Liquid Glass color`).
- Every command lives in the menu bar; context menus mirror it (`the-menu-bar.md › App-specific menus`, `context-menus.md › Best practices`).
- macOS has no Dynamic Type: use system text styles and control font variants, never fixed sizes (`typography.md › Desktop (macOS)`).
