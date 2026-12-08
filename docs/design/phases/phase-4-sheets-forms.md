# Phase 4 — Sheets & forms: labels, native fields, deliberate-delete styling

Goal: every modal flow uses native form vocabulary — persistent field labels, system fields, correct confirmation styling — with the wrapper APIs unchanged from phase 1.

Depends on: phase 1 (control internals).
Design refs: [02-design-system.md](../02-design-system.md) §2, §6, §7. Audit: M1, M4, C3 (move controls), M5.

## Tasks

1. **Persistent field labels.** Every `AppFormTextField` call site gains a visible label: field label above the field (`.font(.headline)`-weight caption per form rows) or `LabeledContent` in form layouts; the existing string becomes the label, and the placeholder (if kept) hints format only (`text-fields.md › Best practices`: "Placeholder text vanishes on typing — also provide a separate persistent label naming the field").
   Files: `SSHKeyNameEditorView` (Key file name), `EditSSHKeyCommentView` (Comment), `SSHKeyPassphraseViews` ×2 (current/new/confirm passphrase), `GenerateSSHKeyView` (Key file name, Comment, Passphrase, Confirm), `SSHConfigHostEditorView` (Host alias, per-property Value fields).
2. **Deliberate-delete styling.** In `DeleteSSHKeyConfirmationView` and `DeleteSSHConfigHostView`: the delete button keeps `.keyboardShortcut(.defaultAction)` and its role for the VoiceOver trait, but drops any custom red-tinted prominence — a deliberate delete is a normal default button ("Delete" / "Delete Both"), per `alerts.md › Buttons` ("Use the destructive style … people didn't deliberately choose"). Cancel stays non-default, Esc works (verify).
3. **Host editor rows.** `SSHConfigPropertyEditorRow`: move controls (`SSHConfigPropertyMoveControls`) get ≥20pt hit targets and a visible ≥24pt column (delete the 12pt width, SSHConfigHostEditorView.swift:382-403); remove-property icon button gets the same. Property picker + value field + identity menu come from phase-1 native internals — verify alignment at 30pt rows, no cropped chrome. Keep the nested ScrollView height band (220–320) and reorder spring, now gated by `accessibilityReduceMotion`.
4. **Validation copy.** Keep inline errors adjacent to their fields; error text switches `.foregroundStyle(.red)` → semantic destructive/` .red` system color via a small `FormErrorText` helper so the pattern is one component (wording already follows `writing.md › Best practices`).
5. **Sheet buttons.** Confirm every sheet: Cancel = `.cancelAction`, primary = `.glassProminent` + `.defaultAction`, spinner shows in the leading slot while performing (already true; re-verify after style swap). One prominent button per sheet (Generate/Save/Add) — "Copy Public Key" style content buttons are plain.
6. **Generate suggestion row.** `AppInlineButton` (now `.link`) keeps its inline placement next to the warning icon; verify the orange icon is `.orange` system and the row reads correctly in dark mode.
7. **Read-only coherence (owner decision 2026-12-08).** Phase 3 gates the entry points to blocked mutations; sheets stay reachable through allowed flows only. Inside every sheet, a mutation blocked by read-only still surfaces the model guard toast (no double-gating of individual fields); no sheet may dead-end: Cancel/Esc always works, and a mutation rejected by the guard leaves the sheet state intact for the user to cancel. Verify after phase 3's gating: no blocked-mutation sheet is reachable without a disabled entry point, and the Generate sheet (allowed in read-only) works fully — generate, refresh, select.
8. **Sheet chrome in the Rex style (owner decision 2026-12-09, visual review of PR #15).** Every modal sheet gets a uniform three-band layout — header / content / footer — matching the owner's Rex reference:
   - **Header:** accent-tinted symbol in a rounded-square chip at the leading edge, a LARGE bold title (semantic title scale, e.g. `.title2.weight(.semibold)` — up from the current size; consult 02-design-system tokens), and a gray secondary subtitle below; one shared header component, each sheet passing its own icon/title/subtitle.
   - **Two hairline dividers:** a system `Divider` under the header and a system `Divider` above the footer button row, on EVERY sheet — header/content/footer separation; semantic `Divider` so light and dark adapt automatically.
   - **Footer:** buttons right-aligned as today. **Cancel stays NEUTRAL per HIG (owner decision 2026-12-09):** standard `.bordered` + `.cancelAction`, NOT Rex's accent-tinted custom — `buttons.md › Roles` ties the accent color to the primary role, and two accent buttons would blur the default action. Primary keeps `.glassProminent` + `.defaultAction`; the spinner keeps its leading slot; delete confirmations keep the deliberate-delete treatment (plain default button + Return, task 2).
   - Apply to every sheet: GenerateSSHKeyView, SSHKeyNameEditorView (rename + duplicate), EditSSHKeyCommentView, SSHKeyPassphraseViews ×2, DeleteSSHKeyConfirmationView, SSHConfigDeleteHostView, SSHConfigHostEditorView (add + edit). Settings' own sheets stay phase-5 scope.
   - Keep all round-1 gains intact: persistent labels, 20pt hit targets, FormErrorText, deliberate-delete, spinner slots, read-only coherence.

## Acceptance

- [ ] Typing in any field never removes its label; VoiceOver reads "Key file name, edit text" (V3 row 9).
- [ ] Delete confirmations: Return performs delete, Esc cancels, no red-tinted default, VoiceOver announces the button as destructive via role.
- [ ] Move/remove controls operable at 20pt+; no clipped hover.
- [ ] Every sheet shows the shared three-band chrome: accent icon chip + large bold title + gray subtitle, a Divider under the header, a Divider above the footer; Cancel neutral bordered, primary glassProminent (owner visual pass, round 2).
- [ ] V1, V2, V3 (rows 1–5, 8–10 on all sheets), V4 clean for touched files (allow-list until phase 6: `NotificationBanner.swift` hand-mixed colors).
