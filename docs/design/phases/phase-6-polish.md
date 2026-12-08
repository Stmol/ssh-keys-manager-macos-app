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

## Acceptance

- [ ] Banner renders as glass in both appearances, under Reduce Transparency (opaque fallback), and remains legible over the key list and detail (V3 rows 1, 3, 6).
- [ ] V4 greps all clean across the whole app.
- [ ] Parity table committed in the PR with no unexplained gaps.
- [ ] README shows the new UI and the macOS 26+ requirement.
- [ ] V5 signed off in the PR description.
