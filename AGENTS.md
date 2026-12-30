# AGENTS.md

Native macOS app (SwiftUI, macOS 26+, Liquid Glass) for SSH key and config management. Xcode project, not SPM. Tests are XCTest in `SSH Keys ManagerTests/`.

## Safety

The app reads and writes the user's real `~/.ssh`.

- Point every test and manual run at a temp workspace (see `temporaryDirectories` in `SSHKeyStoreTests` for the fixture pattern). Never run against the live `~/.ssh`.
- Route every file-mutating feature through the `isReadOnlyModeEnabled` gate. A feature that writes while the gate is on is the highest-severity bug class in this repo.
- `build/` and `dist/` are generated output; keep them out of commits.

## Verification by change type

V1–V5 are defined in the [verification guide](docs/design/03-verification.md). Run the narrowest set that covers the change:

| Change | Run |
| --- | --- |
| SwiftUI view, layout | V1, V3 rows for touched surfaces, V4 |
| Store, service, model logic | V1, V2 |
| New test file | V2, then the wiring check below |
| Release scripts, Makefile | V1, `make release-app` |
| Docs, README | nothing |

Pass criteria live in that document, not here.

## Test wiring

A `.swift` file dropped into `SSH Keys ManagerTests/` without a `PBXFileReference` + `PBXSourcesBuildPhase` entry in `project.pbxproj` is silently skipped: the run passes with `Executed 0 tests`. After adding a test file, copy the pbxproj entries of a sibling test file, then confirm the executed-test count grew — `TEST SUCCEEDED` alone proves nothing.

## One behavior, one path

A behavior reachable from several entrypoints (menu bar, context menu, keyboard shortcut, toolbar button) is implemented once, and every entrypoint routes through the shared path. After changing a shared path, exercise each entrypoint in the [command table](docs/design/command-parity.md).

## Skills

Read the matching skill before starting; pinned versions live in `skills-lock.json`.

| Work | Skill |
| --- | --- |
| Writing or reviewing any Swift/SwiftUI code | `.agents/skills/swiftui-pro/SKILL.md` — correctness, modern API, deprecated-API findings |
| UI design, HIG conformance | `.agents/skills/apple-design/SKILL.md` |
| Liquid Glass API adoption | `.agents/skills/swiftui-liquid-glass/SKILL.md` |

## Release

`make help` lists the release targets. Builds lack a Developer ID signature and notarization. The README explains first launch. Store the release body in `docs/releases/v<version>.md`. The manual workflow builds a preview. Only a matching tag push publishes a release. A local packaging task ends when `make release-assets` prints all three artifact paths.
