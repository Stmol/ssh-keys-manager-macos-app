<a id="readme-top"></a>

<div align="center">

<img src="assets/ssh_keys_manager_app_icon_mini.png" alt="SSH Keys Manager logo" width="112" />

</div>

<h1 align="center">SSH Keys Manager</h1>

<div align="center">

Native macOS app for browsing, copying, generating, and organizing SSH keys and SSH config entries.

</div>

![Keys tab showing the aws_prod key, its fingerprint and public key, and separate buttons to copy each key](assets/screenshots/keys_tab.png)

## Table of Contents

<ol>
  <li><a href="#about-the-project">About The Project</a></li>
  <li><a href="#download">Download</a></li>
  <li><a href="#features">Features</a></li>
  <li><a href="#ai-assisted-development">AI-Assisted Development</a></li>
  <li><a href="#build-from-source">Build From Source</a></li>
  <li><a href="#license">License</a></li>
</ol>

## About The Project

**SSH Keys Manager** is a native macOS application focused on one job: making local SSH key management easier and safer.

It gives you a clean interface for working with private and public key files, reviewing SSH config entries, assigning `IdentityFile` values, and maintaining a local SSH workspace without dropping into a terminal for every routine change.

The app works with the default `~/.ssh` directory, but it can also point to a custom SSH workspace if you keep your keys somewhere else.

<p align="right"><a href="#readme-top">Back to top</a></p>

## Download

You can download a ready-to-run build from the project's [GitHub Releases](../../releases) page.

> [!NOTE]
> SSH Keys Manager requires **macOS 26 or later** and uses the system’s Liquid Glass controls.

> [!IMPORTANT]
> The GitHub release build is currently unsigned and not notarized.
>
> If macOS shows `"SSH Keys Manager.app" is damaged and can't be opened` after you copy the app from the downloaded DMG into `/Applications`, remove the quarantine attribute and launch it again:

```bash
xattr -dr com.apple.quarantine "/Applications/SSH Keys Manager.app"
```

```bash
open "/Applications/SSH Keys Manager.app"
```

<p align="right"><a href="#readme-top">Back to top</a></p>

## Features

### SSH Key Workspace

Browse `~/.ssh` or a custom directory. Select a key to preview its public key and copy either key without displaying private key contents. In **Keys** and **Config**, hover over a field value and click to copy it, or focus it with the keyboard and press Space.

### Generate, Rename, Duplicate, and Remove Keys

Create a key pair with a filename, key type, comment, and optional passphrase. Open the **…** menu in the toolbar or right-click a key in the sidebar to rename it, edit its comment, change its passphrase, duplicate it, reveal it in Finder, or delete it.

### SSH Config Editing

Create, edit, and delete `Host` blocks. Reorder properties within a block and choose private keys for its `IdentityFile` entries. The sidebar shows host reachability. Use the **…** menu or right-click a host to edit or delete it.

![Config tab showing the aws-prod SSH settings and host reachability indicators](assets/screenshots/config_tab.png)

![Editing aws-staging with aws-prod as the jump host and a separate identity file](assets/screenshots/config_edit_host.png)

### Menu Bar Access

In **Settings → Menu Bar**, choose **Dock only**, **Menu bar only**, or **Dock and menu bar**. The menu bar icon lets you copy recent keys without opening the main window. In **Menu bar only** mode, closing or minimizing the window hides it and keeps the app running.

### Read-Only Safety Mode

**Read-only** protects existing SSH files from edits, overwrites, renames, and deletion. You can still inspect and copy keys, generate or duplicate keys into new files, and create an empty `config` if it’s missing.

![Settings with read-only mode enabled, private key copy confirmation, a one-minute clipboard timer and three config backups](assets/screenshots/settings_screen.png)

### Native macOS Experience

Use the **Keys** and **Config** menus or press **⌘N** to create a key or host entry in the active tab. Press **⌘R** to refresh that tab. Open **Settings** with **⌘,** to choose your SSH directory, configure backups and clipboard safety, or change the `ssh-keygen` path.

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

You can build the app yourself from source by cloning the repository.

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
