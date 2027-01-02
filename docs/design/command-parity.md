# Commands and shortcuts

The app has one main window. The toolbar acts on the selection. A sidebar context menu acts on the clicked row, even when another row is selected. An open sheet keeps its target. Commands that open another key or host sheet are disabled while a sheet is active.

## Keys

| Keys menu | Other entrypoints | Availability |
| --- | --- | --- |
| Generate New Key… (⌘N) | Toolbar +, empty sidebar | The form opens in read-only mode, but generation is disabled |
| Copy Public Key / Copy Private Key | Detail buttons, row menu, menu bar icon | Requires the corresponding key. Private copies use the same confirmation and cleanup rules everywhere |
| Copy Fingerprint | Detail value, row menu | Requires a fingerprint |
| Copy Public Key Path / Copy Private Key Path | Detail values | Requires the corresponding path |
| Rename… / Delete… | Key Actions, row menu | Requires write access |
| Edit Comment… | Key Actions, row menu | Requires a public file and write access |
| Change Passphrase… | Add or Change Passphrase in Key Actions and row menu | Requires a private file and write access |
| Duplicate… | Key Actions, row menu | Creates new files, allowed in read-only mode |
| Reveal Key in Finder | Reveal in Finder in Key Actions and row menu | Requires a key |
| Refresh Keys (⌘R) | Sidebar toolbar | Available in read-only mode |
| Reveal SSH Directory (⇧⌘R) | Sidebar directory label | Opens the workspace in Finder |
| Sort order and filter | Sidebar toolbar | All, Complete Pairs and Other Files show counts |

## Config

| Config menu | Other entrypoints | Availability |
| --- | --- | --- |
| Add Host Entry… (⌘N) | Toolbar +, empty sidebar | Requires an existing config and write access |
| Edit Host… / Delete Host… | Edit Entry… / Delete Entry… in the toolbar, Edit… / Delete… in the row menu | Requires a host and write access |
| Refresh Config (⌘R) | Sidebar toolbar | Available in read-only mode |
| Check Host Reachability | Sidebar toolbar | Available in read-only mode |
| Sort order | Sidebar toolbar | Available in read-only mode |

**Create Config** appears in the missing-file detail view. It can create an empty file in read-only mode and never replaces an existing item. The sidebar path reveals the config or opens the directory if the file is absent.

## Shared controls

- **View → Show Keys / Show Config** (⌘1 / ⌘2) switches the toolbar tab. There is no New Window command. ⌘N and ⌘R follow the active tab.
- **Edit → Copy Field** and Space copy a focused value from the active tab. Clicking a value copies it directly.
- **SSH Keys Manager → Settings…** (⌘,) and the menu bar icon open the same Settings window. **Settings → Menu Bar → Show app icon** controls Dock and menu bar visibility.
- **Settings → File Protection** toggles read-only mode. The toolbar badge turns it off.
- Esc cancels sheets. Return confirms a standard form. Generate New Key and Edit Comment use ⌘Return so Return can append a line in the comment field.
