<a id="readme-top"></a>

<div align="center">
  <img src="assets/ssh_keys_manager_app_icon_mini.png" alt="SSH Keys Manager app icon" width="112" />
  <h1>SSH Keys Manager</h1>
  <p>Browse SSH keys, copy public keys and edit SSH config files on your Mac.</p>
  <p><a href="https://github.com/Stmol/ssh-keys-manager-macos-app/releases">Download</a> · <a href="docs/releases/v2.0.md">What’s new in 2.0</a> · <a href="#keyboard-shortcuts">Keyboard shortcuts</a> · <a href="#build-from-source">Build from source</a></p>
</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/keys_tab_dark.png" />
  <img src="assets/screenshots/keys_tab.png" alt="Keys showing the aws_prod fingerprint, file paths, public key preview and separate copy buttons" />
</picture>

**Version 2.0 brings a complete redesign for macOS 26.** Native SwiftUI tabs, a resizable sidebar and Liquid Glass controls put keys and hosts in one window. Settings opens separately, so you can change the language, appearance or file protection without leaving the item you’re working on.

## Download

Download the DMG from [GitHub Releases](https://github.com/Stmol/ssh-keys-manager-macos-app/releases), open it and drag **SSH Keys Manager** to Applications. Version 2.0 requires **macOS 26 or later** and runs on Apple silicon and Intel Macs. For macOS 14 or 15, use [version 1.6](https://github.com/Stmol/ssh-keys-manager-macos-app/releases/tag/v1.6).

> [!IMPORTANT]
> The release build has no Developer ID signature or notarization. If macOS blocks first launch, verify that you downloaded the DMG from this repository. You can also [build from source](#build-from-source).
>
> If you trust the download and macOS reports that the app is damaged, the following commands remove quarantine from this copy and launch it.

```bash
xattr -dr com.apple.quarantine "/Applications/SSH Keys Manager.app"
open "/Applications/SSH Keys Manager.app"
```

## Features

### Keys and folders

Start with `~/.ssh` or choose a workspace under **Settings → SSH Keys Directory**. Turn on **Include Subfolders** to scan all subfolders or search for specific folders. Keys with matching filenames show their folder names.

- Search at the top of the sidebar. Sort the list or filter by **All**, **Complete Pairs** and **Other Files**.
- Preview a public key and copy either key without displaying private key contents. Click a detail value to copy its full text, including a fingerprint or path.
- Press **⌘N** to generate a pair with a filename, key type, comment and optional passphrase. Use **…** or right-click a row to rename, edit a comment, add or change a passphrase, duplicate, reveal in Finder or delete.

### SSH config

Open **Config** to inspect `Host` blocks and check reachability. Press **⌘N** to add a host. Use **…** or right-click a row to edit or delete one. If the workspace has no `config`, choose **Create Config** first.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/config_tab_dark.png" />
  <img src="assets/screenshots/config_tab.png" alt="Config with aws-prod selected and host reachability indicators in the sidebar" />
</picture>

Use the arrows to reorder properties and the key menu to select an `IdentityFile`. Repeated identity files keep their order. The app quotes selected paths that contain spaces and updates matching references when you rename a key. If another editor changes the config, refresh before editing or deleting a host.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/config_edit_host_dark.png" />
  <img src="assets/screenshots/config_edit_host.png" alt="Editing aws-staging with aws-prod as its jump host and a separate identity file" />
</picture>

In Settings, choose two or four spaces for indentation and keep up to five backups alongside the config. Backups are off by default. You can also select a different `ssh-keygen` executable under **External Tools**.

### Language, theme and menu bar

- **Settings → General → Language** follows macOS by default. Choose English, Русский or 简体中文 to change the app language immediately.
- **Theme** offers **Adaptive**, **Light** and **Dark**. Adaptive follows macOS. Light and Dark apply only to SSH Keys Manager.
- **Settings → Menu Bar → Show app icon** offers **Dock only**, **Menu bar only** and **Dock and menu bar**. The menu bar icon lets you copy from the ten newest keys, see the result and reopen the main window. Closing the window keeps the app running. In menu-bar-only mode, minimizing also hides it.

### Read-only safety mode

Enable **Settings → File Protection → Read-only** to block key generation and edits, overwrites, renames and deletion of existing SSH files. You can still inspect, copy or duplicate keys into new files and create a missing empty `config`. Click the **Read-only** toolbar badge to turn protection off.

**Clipboard Safety** controls private key copy confirmation and timed clearing. If you pause confirmation until restart, you can re-enable it immediately in Settings. The timer leaves newer clipboard contents alone. Keep the app running until the timer expires.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/settings_screen_dark.png" />
    <img width="640" src="assets/screenshots/settings_screen.png" alt="Settings showing Language, Theme, Read-only, clipboard controls, subfolder scanning and three config backups" />
  </picture>
</p>

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌘1 / ⌘2 | Switch to Keys / Config |
| ⌘N | Generate a key or add a host in the active tab |
| ⌘R | Refresh the active tab |
| ⇧⌘R | Reveal the SSH directory in Finder |
| ⌘, | Open Settings |
| ↑ / ↓ | Move through the focused sidebar list |
| Space | Copy a focused detail value, also available via **Edit → Copy Field** |
| Esc | Cancel a sheet or private key copy prompt |
| Return | Confirm a standard form |
| ⌘Return | Submit Generate New Key or Edit Comment |

## Accessibility

Keyboard focus reveals the same copy controls as hovering. Toolbar buttons, form controls and status indicators include VoiceOver labels. Host indicators adapt to increased contrast and use distinct symbols with **Differentiate Without Color**. **Reduce Motion** stops the checking pulse and reduces animations. Click a notification to dismiss it or hover over a standard notification to pause its timer.

<p align="right"><a href="#readme-top">Back to top</a></p>

## AI-Assisted Development

> [!IMPORTANT]
> This project was created with significant AI assistance, and that is intentional and transparent.
>
> Parts of the codebase were generated with AI, but the application was not shipped as unchecked output. The generated code was reviewed, corrected, and validated by a human developer before being kept in the project.
>
> To inspect a workspace while protecting existing files, enable [Read-only mode](#read-only-safety-mode).

<p align="right"><a href="#readme-top">Back to top</a></p>

## Build From Source

Use Xcode with the macOS 26 SDK or later. Run the command-line builds from the repository root.

### Option 1: Open in Xcode

```bash
git clone https://github.com/Stmol/ssh-keys-manager-macos-app.git
cd ssh-keys-manager-macos-app
open "SSH Keys Manager.xcodeproj"
```

Then build and run the `SSH Keys Manager` scheme from Xcode.

### Option 2: Build a Release DMG from the command line

The repository includes a release packaging pipeline that builds an unsigned macOS release and produces a DMG locally.

```bash
git clone https://github.com/Stmol/ssh-keys-manager-macos-app.git
cd ssh-keys-manager-macos-app
make release-dmg VERSION=v2.0
```

Or build the full set of release assets:

```bash
make release-assets VERSION=v2.0
```

This produces:

- `dist/SSH-Keys-Manager-v2.0.dmg`
- `dist/SSH-Keys-Manager.dmg`
- `dist/SSH-Keys-Manager-v2.0-dSYMs.zip`

### Option 3: Build a Local Release App and Install It into `/Applications`

If you want to use the app on your own Mac like a regular application, you can build the release `.app` locally and copy it into `/Applications`:

```bash
git clone https://github.com/Stmol/ssh-keys-manager-macos-app.git
cd ssh-keys-manager-macos-app
make release-app VERSION=v2.0
ditto "build/release/Products/Release/SSH Keys Manager.app" "/Applications/SSH Keys Manager.app"
open "/Applications/SSH Keys Manager.app"
```

The locally built app is usually the simplest option for personal use because it does not come from a quarantined internet download.

<p align="right"><a href="#readme-top">Back to top</a></p>

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.

<p align="right"><a href="#readme-top">Back to top</a></p>
