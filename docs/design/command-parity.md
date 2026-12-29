# Command parity table (phase 6)

Every user-facing command, mapped across the three delivery surfaces: menu bar, in-view action (toolbar / detail view / empty state), and context menu. HIG rule: every command lives in the menu bar; context menus mirror it. Gaps are either filled (this phase) or explicitly recorded as a decision below — no unexplained gaps.

## Keys area

| Command | Menu bar | In-view | Context menu (row) | Notes |
| --- | --- | --- | --- | --- |
| Generate New Key… | Keys › Generate New Key… (⌘N, never disabled in read-only) | Toolbar primary button (every width mode, both clusters) | — | Sheet-hosted at shell root; read-only-safe (new file creation) |
| Copy Public Key | Keys › Copy Public Key (selected key) | Button below the selectable public key | Copy Public Key | Disabled without a target or a usable public key record. If the record changes on disk, refresh the list before copying. |
| Copy Private Key | Keys › Copy Private Key (selected key) | Detail action card button | Copy Private Key | Filled this phase: selected-key counterpart added to the Keys menu; disabled when no selection or no private key file |
| Copy Fingerprint | Keys › Copy Fingerprint (selected key) | Fingerprint row context menu | Copy Fingerprint | Copies the full fingerprint |
| Refresh Keys | Keys › Refresh Keys (⌘R) | Toolbar Refresh button (+ overflow menu in narrow cluster) | — | Acts on the active area per the ⌘R semantics |
| Reveal SSH Directory | Keys › Reveal SSH Directory (⇧⌘R) | — | — | Area-level command; per-key reveal lives below |
| Reveal Key in Finder | Keys › Reveal Key in Finder | Key Actions › Reveal in Finder | Reveal in Finder | Reveals the available files |
| Rename Key | Keys › Rename… | Key Actions › Rename… | Rename… | Disabled in read-only mode |
| Duplicate Key | Keys › Duplicate… | Key Actions › Duplicate… | Duplicate… | Creates new files, allowed in read-only mode |
| Edit Comment | Keys › Edit Comment… | Key Actions › Edit Comment… | Edit Comment… | Requires a public file and write access |
| Change / Add Passphrase | Keys › Change Passphrase… | Key Actions › Change / Add Passphrase… | Change / Add Passphrase… | Requires a private file and write access. The sheet follows the key’s protection state |
| Delete Key | Keys › Delete… | Key Actions › Delete… | Delete… | Requires confirmation and write access |
| Copy Public Key Path | Keys › Copy Public Key Path | Public Key Path row context menu | — | Copies the full path. Disabled in Keys when the public key path is missing |
| Copy Private Key Path | Keys › Copy Private Key Path | Private Key Path row context menu | — | Copies the full path. Disabled in Keys when the private key path is missing |
| Copy from menu bar extra | — | — | — | Status-item NSMenu offers Copy Public/Private Key per key (quick-access surface, not a window command) |

## Config area

| Command | Menu bar | In-view | Context menu (row) | Notes |
| --- | --- | --- | --- | --- |
| Add Host Entry… | Config › Add Host Entry… (⌘N; disabled in read-only, closed and open menus) | Toolbar primary button (disabled, never hidden, in read-only; also in narrow overflow position) | — | Sheet-hosted at shell root; blocked in read-only (config write) |
| Refresh Config | Config › Refresh Config (⌘R) | Toolbar Refresh button (+ overflow menu in narrow cluster) | — | Acts on the active area per the ⌘R semantics |
| Check Host Reachability | Config › Check Host Reachability | Toolbar button (+ overflow menu in narrow cluster) | — | Read-only-safe |
| Edit Entry | — | Detail Edit Entry button (sheet) | Edit… | Decision: detail-view hosted, sheet-based; read-only disables |
| Delete Entry | — | Detail Delete Entry button (confirmation sheet) | Delete… | Decision: deliberate-delete flow hosted in the detail view; read-only disables |
| Create Config (empty state) | — | Empty-state primary action | — | Config-file-missing recovery; also disabled in read-only via the mutation runner |

## App-level

| Command | Menu bar | In-view | Notes |
| --- | --- | --- | --- |
| Settings… | App › Settings… (⌘,) | — | Opens the settings window scene |
| New Window | File › New Window | — | ⌘N deliberately reassigned to the area New command; File keeps the command without a shortcut |
| Show Keys / Show Config | View menu (⌘1 / ⌘2) | Tab bar | Never triggered by ⌘N/⌘R |
| Minimize / status item | system + App menu | Settings toggle | Out of parity scope |

## Decisions recorded

1. **Copy Public/Private Key and Copy Fingerprint gained a Keys-menu counterpart** (the phase-file example gap): they act on the selected key, disable with the selection, and are read-only-safe. No keyboard shortcuts assigned to avoid collisions with the router-managed ⌘N/⌘R.
2. **Key Actions** in the Keys toolbar acts on the selected key. The row context menu targets the clicked key. Both menus and the Keys menu capture the target when opening a sheet, so changing the selection while it is open cannot redirect an operation.
3. Read-only gating follows the mutation rules everywhere it appears: Generate New Key and Duplicate stay enabled; Rename, Comment, Passphrase, Delete, Edit/Delete Entry, Add Host Entry disable.
