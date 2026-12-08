# 03 — Verification protocol (per phase, then release)

Every phase PR must pass **V1–V4**. Phase 6 additionally passes **V5**. Agents copy the checklist into the PR description and tick items there.

## V1 — Build

```bash
cd "/Users/stmol/Projects/apps/ios_ssh-keys-manager"
xcodebuild -project "SSH Keys Manager.xcodeproj" \
  -scheme "SSH Keys Manager" -configuration Debug \
  -destination 'platform=macOS' build 2>&1 | tail -5
```

Pass: `BUILD SUCCEEDED`, zero warnings introduced by the phase (pre-existing warnings must not grow). Local toolchain: Xcode 27.2 / macOS 27.2 SDK — deployment target stays 26.0.

## V2 — Unit tests

```bash
xcodebuild test -project "SSH Keys Manager.xcodeproj" \
  -scheme "SSH Keys Manager" -destination 'platform=macOS' 2>&1 | tail -5
```

Pass: all existing tests green (`SSHKeyStoreTests`, `SSHKeyFileActionsTests`, `PrivateKeyCopyConfirmationTests`). No behavioral store/service changes are in scope of any phase; a test failure means the phase touched logic it must not touch.

## V3 — Runtime HIG checklist (manual, in the running app)

Environment: run the Debug build straight from Xcode (⌘R) — the local toolchain is macOS 27.2 with the Xcode 27 SDK, so rows 1–7 exercise the refreshed glass; when a macOS 26 machine is available, repeat rows 1–7 there (glass rendering differs between 26 and 27). Phase PRs contain only phase changes: the plan docs land on `master` once, before phase 1, and are not part of any phase PR.

Run once per phase, on the surfaces the phase touched. Each row is pass/fail + one-line note.

| # | Check | Expected |
| --- | --- | --- |
| 1 | Appearance light / dark / Auto | no hand-tuned colors; surfaces adapt; no glowing whites in dark |
| 2 | System accent: multicolor + graphite + one custom accent | selection/prominent buttons follow it everywhere; no leftover hard accent |
| 3 | Reduce Transparency ON | glass surfaces go opaque, text stays legible, layout holds |
| 4 | Increase Contrast ON | separators/fills strengthen; no thin gray-on-gray |
| 5 | Reduce Motion ON | no pulsing, no slide/morph animations; busy states still communicate (static indicator) |
| 6 | Liquid Glass preference slider (26.1+ clear↔tinted) | banner and bars stay legible across the range |
| 7 | Window sizes: 960×660 (min), 1400×900, narrow-tall drag | toolbar overflows into the system overflow menu (never clipped), lists reflow, no fixed-width traps |
| 8 | Keyboard-only pass: Tab/⇧-Tab, arrows in lists, Space/Return, Esc closes sheets, ⌘1/2 tabs, ⌘, settings (phase 5+) | every control focusable and operable; visible focus |
| 9 | VoiceOver spot check on changed controls | labels read sensibly (no "button", no empty toggles) |
| 10 | Hover/press on every changed control | system-provided states only; no dead or double-painted states |
| 11 | Full Keyboard Access (if available) | reachable and operable |

## V4 — Static regression guards

Run all; every line must print nothing, except files a phase explicitly allow-lists (each phase file states its own allow-list; the end state after phase 6 is all-empty). `grep` exit code 1 (no match) is the passing state — wrap accordingly when scripting.

```bash
cd "/Users/stmol/Projects/apps/ios_ssh-keys-manager/SSH Keys Manager"
echo "== fixed-size fonts (whole tree) ==" && grep -rn '\.system(size:' . ; \
echo "== hand-mixed colors ==" && grep -rn 'calibratedRed\|Color(red:' . ; \
echo "== ungated repeatForever ==" && grep -rn 'repeatForever' . ; \
echo "== tap-gesture interactivity ==" && grep -rn 'onTapGesture' Features Shared App ; \
echo "== empty toggle labels ==" && grep -rn 'Toggle(""' Features ; \
echo "== compatibility key ==" && grep -rn 'UIDesignRequiresCompatibility' ../"SSH Keys Manager.xcodeproj" ; \
echo "== solid divider under bars ==" && grep -n 'Divider()' App/Shell/AppShellView.swift
```

## V5 — Release readiness (phase 6 only)

1. All of V1–V4 clean.
2. `make release-app` builds the Release .app; launch it once from `build/release`.
3. Re-run V3 in the Release build (Release can differ from Debug in materials edge cases).
4. Accessibility Inspector audit on the main window + settings window: run "Run Audit" on each, fix Criticals.
5. README screenshots (`assets/screenshots/`) refreshed from the new UI; README copy matches new navigation (no Settings tab, ⌘,).
6. Versioned smoke: DMG from `make release-dmg` mounts and launches on macOS 26 and macOS 27 if both are available; on 27 confirm the refreshed glass appearance renders (SDK-built).

## Agent report format (PR description)

```
Phase: <n> — <title>
Build: BUILD SUCCEEDED (<warnings delta>)
Tests: <n> passed, 0 failed
V4: <each grep: clean | allow-list with reason>
V3: <rows 1–11 with pass/fail + notes; N/A rows marked>
Audit findings addressed: <C1..L4 ids from 01-audit.md>
Screenshots: <paths in PR>
```
