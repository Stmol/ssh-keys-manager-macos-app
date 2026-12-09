# Command parity table (phase 6)

Every user-facing command, mapped across the three delivery surfaces: menu bar, in-view action (toolbar / detail view / empty state), and context menu. HIG rule: every command lives in the menu bar; context menus mirror it. Gaps are either filled (this phase) or explicitly recorded as a decision below — no unexplained gaps.

## Keys area

| Command | Menu bar | In-view | Context menu (row) | Notes |
| --- | --- | --- | --- | --- |
| Generate New Key… | Keys › Generate New Key… (⌘N, never disabled in read-only) | Toolbar primary button (every width mode, both clusters) | — | Sheet-hosted at shell root; read-only-safe (new file creation) |
| Copy Public Key | Keys › Copy Public Key (selected key) | Detail action card button | Copy Public Key | Filled this phase: selected-key counterpart added to the Keys menu; disabled when no selection or no public key file |
| Copy Private Key | Keys › Copy Private Key (selected key) | Detail action card button | Copy Private Key | Filled this phase: selected-key counterpart added to the Keys menu; disabled when no selection or no private key file |
| Copy Fingerprint | Keys › Copy Fingerprint (selected key) | Detail content copy control | Copy Fingerprint | Filled this phase: selected-key counterpart added to the Keys menu; disabled when no selection |
| Refresh Keys | Keys › Refresh Keys (⌘R) | Toolbar Refresh button (+ overflow menu in narrow cluster) | — | Acts on the active area per the ⌘R semantics |
| Reveal SSH Directory | Keys › Reveal SSH Directory (⇧⌘R) | — | — | Area-level command; per-key reveal lives below |
| Reveal Key in Finder | — | Detail action card button | Reveal in Finder | Decision: detail-view hosted (per-key object command; the row and detail both expose it; the Keys menu hosts area-level commands only) |
| Rename Key | — | Detail action card button (sheet) | Rename… | Decision: detail-view hosted, sheet-based; read-only disables |
| Duplicate Key | — | Detail action card button (sheet) | Duplicate… | Decision: detail-view hosted, sheet-based; read-only-safe |
| Edit Comment | — | Detail action card button (sheet) | — | Decision: detail-view hosted, sheet-based; read-only disables |
| Change / Add Passphrase | — | Detail action card button (sheet) | — | Decision: detail-view hosted, sheet-based; read-only disables |
| Delete Key | — | Detail action card button (confirmation sheet) | Delete… | Decision: deliberate-delete flow hosted in the detail view; read-only disables |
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
2. **Sheet-based object commands stay detail-view hosted** (Rename, Duplicate, Edit Comment, Passphrase, Delete, Reveal per key; Edit/Delete Entry): each already lives in the detail view's action cards and in the row context menus where it is object-scoped. Adding sheet-presenting items for every selected object to the menu bar would duplicate the detail view's primary role without a command-bar benefit; the menu bar keeps area-level commands. The row context menu mirrors the detail view (HIG context-menu guidance).
3. Read-only gating follows the mutation rules everywhere it appears: Generate New Key and Duplicate stay enabled; Rename, Comment, Passphrase, Delete, Edit/Delete Entry, Add Host Entry disable.
