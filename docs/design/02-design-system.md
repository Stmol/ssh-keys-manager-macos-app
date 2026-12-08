# 02 — Design System: SSH Keys Manager on Liquid Glass (macOS 26+)

Locked decisions (2026-12-08): floor **macOS 26.0**, build with the Xcode 27 SDK, full platform alignment, **keep component APIs and swap internals**, **system accent color** (AccentColor stays empty), verification = build + unit tests + HIG checklist per phase. 27-only APIs are optional enhancements behind `if #available(macOS 27, *)`.

Guideline sources: `materials.md`, `liquid-glass.md` (curated), `color.md`, `typography.md`, `accessibility.md`, `motion.md`, plus the component pages cited in [01-audit.md](01-audit.md).

## 1. The two layers (the one rule that governs everything)

| Layer | In this app | Material |
| --- | --- | --- |
| Functional (floating) | window toolbar + tab bar, sidebar chrome, sheets, popovers, menus, the notification banner | **Liquid Glass** — system components get it automatically; the only custom glass surface is the banner |
| Content | key/host lists' row text, InfoCards, detail fields, form rows, settings cards, badges, empty states | opaque or standard fills (`.background`, `.quaternary`), system text colors — **never** `glassEffect` |

`liquid-glass.md › Where the material belongs`: "Glass appears only on floating controls and navigation. Glass on app backgrounds, cards, list rows, or content containers is a defect." The app already obeys this by accident (nothing draws glass); the migration must not "fix" content cards by glassing them.

Restraint budget (checklist item 2): **at most one custom glass surface per view**. Current plan: the notification banner only. If a future feature needs more, group them in a `GlassEffectContainer(spacing:)`.

## 2. Typography

| Role | Style | Notes |
| --- | --- | --- |
| Detail/section titles | `.largeTitle.weight(.semibold)` / `.title3.weight(.semibold)` | as today (DetailTitle, SectionHeader) |
| Row titles | `.headline` | as today |
| Body & field text | `.body` (13pt system default) | never `.system(size: 13)` |
| Secondary/meta | `.subheadline` / `.caption` + `.foregroundStyle(.secondary)` | as today |
| Paths, fingerprints, key types, file names | `.system(.body, design: .monospaced)` | identity of the app — keep everywhere values are data |
| Controls | default label font (no explicit `.font`) | system styles size themselves; `typography.md › Using system fonts` |

Ban list after migration: `.system(size:)` in controls (all 24 occurrences), custom `.font` on system-styled buttons. Minimum text size 10pt (`typography.md › Ensuring legibility`); weights Regular–Bold only.

## 3. Spacing & metrics (`AppControlMetrics`, revised)

| Token | Value | Rule |
| --- | --- | --- |
| `buttonHeight` | system (remove fixed 32) | let `.glass`/prominent size themselves; wrappers only pad |
| `controlMinHit` | 28 (default) / **20 hard minimum** | `accessibility.md › Mobility`, liquid-glass checklist item 7 |
| `interControlSpacing` | ≥ 12 around bezel elements | `accessibility.md › Mobility` |
| `cardSpacing` | 14 (unchanged) | between InfoCards in a detail stack |
| `cardPadding` | 16–22 (unchanged) | inside InfoCards |
| `sheetPadding` | 24 (unchanged) | modal content |
| corner radii | system-drawn everywhere; content cards 10–16 with `.continuous` | don't fight system radii (`toolbars.md › Best practices`: custom components must match concentric radii) |

## 4. Color

- Accent: **system**. The user's accent (or graphite) drives selection, prominent buttons, sidebar icons — no app override.
- All fills and strokes are semantic: `.primary/.secondary` for hierarchy, `.background`/`.quaternary` for surfaces, `separatorColor`-derived `.quaternary` strokes for card borders. Delete every hand-mixed RGB (audit H8): `SecondarySurfaceBackground` → `.background(.quaternary)` (+ existing `.quaternary` stroke), banner palette → system status colors, footer heart → `.pink`/`.red` system color.
- Status: green/orange/red **system** colors, always paired with an icon and text (`color.md › Inclusive color`); selected row content flips to `.white` on the system selection fill — the system does this once rows live in a `List`.
- Prominence: the accent paints **backgrounds** of prominent actions (`.glassProminent`), never labels (audit H7). Budget: one prominent action per view (Generate / Add Host / sheet primary); "Copy Public Key" in the detail drops to secondary.
- Dark mode: no custom branches; every surviving custom color must be a dynamic system color. Test with Auto appearance switching (`dark-mode.md › Best practices`).

## 5. Materials & glass usage

- Bars, sheets, popovers, menus, Settings window: **system components only** — they adopt Liquid Glass and the scroll-edge effect with zero code. Do not paint backgrounds under them (`toolbars.md › Best practices`: "Reduce custom toolbar backgrounds and tinted controls").
- Scroll edge effect: automatic once lists scroll under a real toolbar/sidebar. Prefer the default style; no `Divider()` under bars (`scroll-views.md › Scroll edge effects`).
- Banner (the single custom glass surface): `glassEffect(.regular, in: .capsule)` on macOS 26; monochrome label + status-colored icon; shadow and hand-tinted fills deleted. Glass variants: `regular` everywhere — `clear` is reserved for floating over media, which this app never has (`liquid-glass.md › Which variant`).
- Reduce Transparency/Increase Contrast/Liquid Glass preference: the system retraces glass automatically; custom code adds nothing except verifying legibility (verification doc item V4).

## 6. Component spec (keep API, swap internals)

| Component | New internals | Notes |
| --- | --- | --- |
| `AppButton(tone: .secondary)` | `.buttonStyle(.bordered)` + `.buttonBorderShape(.capsule)` + `.controlSize(.large)` | capsule is the app-wide button shape vocabulary; uniform `.large` keeps row rhythm (owner decision 2026-12-08) |
| `AppButton(tone: .primary)` | `.buttonStyle(.glassProminent)` + `.buttonBorderShape(.capsule)` + `.controlSize(.large)` | one per view; accent background, label never tinted |
| `AppButton(tone: .destructive)` | `Button(role: .destructive)` + `.buttonStyle(.bordered)` + `.buttonBorderShape(.capsule)` + `.controlSize(.large)` | red tint from role; in deliberate-delete sheets keep `.keyboardShortcut(.defaultAction)` (Return) but drop the red prominence — see M4 |
| `AppInlineButton` | `.buttonStyle(.link)` | inline text action ("Use suggested name") |
| `AppFormMenuPicker` | standard bordered pop-up button: `Picker` + `.pickerStyle(.menu)`; system bezel, no custom chrome | pop-up button per `pop-up-buttons.md` — the bordered variant is the platform default (Xcode's indentation selector, System Settings rows); pixel-probe facts on macOS 26: the borderless variant's trigger is uncustomizable (label closure ignored) and has a 4.25pt value-to-chevron gap with asymmetric padding, while the bordered variant has a 19pt gap and balanced 13/11pt padding; never constrain it with fixed-width frames (bezel-era workaround that truncates labels) |
| `AppPopupPicker` | `Picker` + `.pickerStyle(.menu)` | native pop-up button; keep wrapper for `help`/width; content-hugging (no call site relies on fixed width today) |
| `AppFormMenuButton` / `AppFormIconMenuButton` | `Menu` with label closure | pull-down pattern; ≥3 items (`pull-down-buttons.md › Best practices`) |
| `AppFormMenuControlLabel`/`IconControlLabel`/`IconMenuControlLabel` | deleted | system draws pop-up chrome |
| `AppFormTextField` | `TextField`/`SecureField`, default macOS style, **+ persistent label** | see phase 4; keep secure mode |
| `AppFormIconButton` / `AppFormPlainIconButton` / `ToolbarIcon` | borderless `Button` + `Label` (icon + hidden title) in toolbars; ≥20pt hit | custom fills/strokes deleted |
| `AppPopoverOptionButton` + popover pickers (`SortOrderMenu`, `SSHKeyFilterMenu`) | `Menu`/`Picker` in toolbar items | native menus with checkmarks (audit P5) |
| `SearchField` | deleted; `.searchable(text:placement:)` per area | trailing toolbar placement, target-named placeholder |
| `InfoCard` / `SecondarySurfaceBackground` | `.background(.quaternary)` + `.quaternary` stroke, cornerRadius 10–16 | content layer — never glass |
| `NotificationBannerView` | `glassEffect(.regular, in: .capsule)` + semantic status icon + `.primary` label | see phase 6 |
| `AppToolbarButtonStyle` (scale/opacity press) | deleted | system press states |
| `EmptyStateView` both variants | unchanged except buttons inherit new `AppButton` | primary action kept |
| `HeaderTabsView` / `HeaderTabPicker` | deleted; native `TabView` | phase 2 |
| `AppSidebarPanel` | restructured into `NavigationSplitView` sidebar content | phase 3 |
| `RevealPathLabel` | `Button` + `.buttonStyle(.link)`-like plain style, keep path reveal + help | real control, keyboard focusable |

New rules for wrappers: they exist to (a) apply the system style in one place, (b) attach `help`/accessibility labels, (c) enforce metrics. No wrapper draws chrome.

## 7. Interaction & motion

- Press/hover states come from system styles; custom `scaleEffect`/`opacity` press feedback is deleted everywhere (`motion.md › Providing feedback`: no own motion on frequent interactions).
- Continuous animation only while meaningfully busy: reachability checking → `.symbolEffect(.pulse)` on the status symbol; **all** animation branches on `@Environment(\.accessibilityReduceMotion)` — with it on, checking shows a static glyph (or `ProgressIndicator`-style pulse the system already reduces).
- Banner: slide+fade stays, `reduceMotion` switches to fade only; auto-dismiss pauses on hover, click dismisses.
- Heartbeat footer: single beat on appear, gated by `reduceMotion` (keep the voice, drop the choreography if it fights).

## 8. Accessibility states (must hold after every phase)

- Reduce Transparency: system glass goes opaque automatically; content layer is already opaque → nothing to implement, only verify (V4).
- Increase Contrast: semantic colors adapt; no hand-mixed values may remain (V4 grep).
- Reduce Motion: no infinite/repeat animation without a gate (V4 grep `repeatForever`).
- Keyboard: every interactive element is a real control (`Button`/`Toggle`/`Picker`/`List` selection); no `onTapGesture` interactivity; sheets respond to Esc/Return as today.
- VoiceOver: every control has a label — toggles get real titles, icon buttons keep `help`-backed labels, row groups stay `accessibilityElement(children: .combine)` where they already are.

## 9. App-level structure (target shapes)

```
WindowGroup (min 960×660)              Settings scene (⌘,)
└─ TabView  [.keys, .config]           └─ single pane "SSH Keys Manager Settings"
   ├─ Keys:  NavigationSplitView      └─ Form sections (7 cards → labeled rows)
   │    ├─ Sidebar: list + search-in-toolbar
   │    └─ Detail: InfoCards (content layer)
   └─ Config: NavigationSplitView (same shape)
Menu bar: [App] File Edit View Keys Config Window Help
Toolbar per area: [title] … [filter] [sort] [refresh] [search ⇢] [Generate/Add ⌘N prominent]
Status item: native NSMenu, toggle "Show in menu bar" (default on)
```
