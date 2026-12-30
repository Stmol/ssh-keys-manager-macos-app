# Verification

Run the checks selected in [AGENTS.md](../../AGENTS.md). Record the commit, OS and Xcode versions, warnings, failures and any unverified manual checks.

## V1 — Debug build

From the repository root, build the shared scheme for macOS. Require a successful build and investigate new warnings.

```bash
xcodebuild -project "SSH Keys Manager.xcodeproj" -scheme "SSH Keys Manager" \
  -configuration Debug -destination 'platform=macOS' build
```

## V2 — XCTest

Use a temporary home for the test host and a temporary SSH directory. For an app-hosted test run, set `HOME` and `CFFIXED_USER_HOME` in the test target’s environment and set `sshDirectoryPath` in the temporary host preferences. Do not pass global preference overrides to every test suite. Each store test creates its own fixtures.

Build for testing, then run XCTest against that isolated environment. Check the executed count and test names, including new cases. All tests must pass. Repeat localization changes in English, Russian and Simplified Chinese.

## V3 — Runtime checks

Use a temporary workspace with sample keys and a config. Check affected surfaces in Debug and repeat the release pass on the packaged app. Record which checks used simulated input.

1. Check Adaptive, Light and Dark with system accent changes. Verify English, Russian and Simplified Chinese labels, including open sheets.
2. Check Reduce Transparency, Increase Contrast, Reduce Motion, Differentiate Without Color and available Liquid Glass appearance settings. Verify legible controls, distinct statuses and static feedback when motion is reduced.
3. Resize the main content from 960 × 660 to 1400 × 900. Drag the sidebar through the toolbar overflow threshold. Verify Settings at 480 and 720 points wide.
4. Exercise [commands](command-parity.md) from their menus, toolbar, row menus, keyboard and menu bar icon. Test read-only mode, missing config, cancel and selection changes.
5. Check hover, focus, Tab, Shift-Tab, arrows, Space, Return, Esc and shortcuts. Check spoken VoiceOver labels and Full Keyboard Access. Confirm every action remains reachable.

## V4 — Static checks

Check app sources for fixed point-size fonts, hardcoded RGB colors, unbounded repeating animations, tap gestures replacing controls, empty toggle labels and a divider under the shell toolbar. Check the project for `UIDesignRequiresCompatibility`. Investigate any matches. Run `git diff --check`.

## V5 — Release checks

- Complete V1–V4 and record limitations. Audit the main window and Settings with Accessibility Inspector and investigate critical findings.
- Run `make release-app VERSION=v2.0` and `make release-assets VERSION=v2.0` with the intended version. Verify the app name, version, build, minimum OS, arm64 and x86_64 slices, matching dSYM UUIDs and identical DMG copies.
- Mount the versioned DMG read-only. Check its Applications link and launch the app with temporary preferences and SSH files. Test macOS 26 and 27 where available.
- Verify README screenshots, names and shortcuts. Generate the notes from a clean checkout with `bash scripts/generate-release-notes.sh --current-tag v2.0 --output "$TMPDIR/ssh-release-notes.md"` and check the previous tag and comparison link.
- A manual workflow run previews artifacts and notes. Publishing requires a separate, explicitly authorized tag push.
