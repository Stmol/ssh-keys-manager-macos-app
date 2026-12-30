import AppKit
import Observation

final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private var copyResult: AppNotification?
    private let model: AppModel
    private let showApp: () -> Void
    private let hideApp: () -> Void
    private let isMainWindowVisible: () -> Bool

    init(
        model: AppModel,
        showApp: @escaping () -> Void,
        hideApp: @escaping () -> Void,
        isMainWindowVisible: @escaping () -> Bool
    ) {
        self.model = model
        self.showApp = showApp
        self.hideApp = hideApp
        self.isMainWindowVisible = isMainWindowVisible
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        super.init()

        observeLanguage()
        menu.delegate = self
        statusItem.menu = menu

        requestKeysIfNeeded()
    }

    func removeFromStatusBar() {
        statusItem.menu = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
        // Retry failed loads for the next opening without mutating a tracking menu.
        requestKeysIfNeeded()
    }

    private func requestKeysIfNeeded() {
        Task { [model] in
            guard !model.isLoadingKeys else { return }
            await model.loadKeysIfNeeded()
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        // Only consume the result displayed in this menu, never a new one
        // that arrived while the menu was already tracking.
        guard let copyResult, menu.items.first?.representedObject as? UUID == copyResult.id else { return }
        showCopyResult(nil)
    }

    private func showCopyResult(_ result: AppNotification?) {
        copyResult = result
        configureButton()
    }

    private func observeLanguage() {
        withObservationTracking {
            _ = L10n.locale
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeLanguage()
            }
        }
        configureButton()
    }

    private func configureButton() {
        guard let button = statusItem.button else {
            return
        }

        let label = copyResult.map { L10n.text("SSH Keys Manager. \($0.kind.accessibilityName). \($0.message)") } ?? "SSH Keys Manager"
        let image = NSImage(systemSymbolName: "key.horizontal.fill", accessibilityDescription: label)
            ?? NSImage(systemSymbolName: "key.fill", accessibilityDescription: "SSH Keys Manager")
        image?.size = NSSize(width: 18, height: 18)
        image?.isTemplate = true

        button.image = image
        button.title = copyResult.map { $0.kind == .success ? "✓" : "!" } ?? ""
        button.imagePosition = copyResult == nil ? .imageOnly : .imageLeading
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    @MainActor
    private func rebuildMenu() {
        menu.removeAllItems()

        if let copyResult {
            let item = NSMenuItem(title: copyResult.message, action: nil, keyEquivalent: "")
            item.image = NSImage(
                systemSymbolName: copyResult.kind.systemImage,
                accessibilityDescription: copyResult.kind.accessibilityName
            )
            item.representedObject = copyResult.id
            item.isEnabled = false
            menu.addItem(item)
            menu.addItem(.separator())
        }

        if model.recentKeys.isEmpty {
            let title: String
            if model.loadedKeysDirectoryPath == model.sshDirectoryPath {
                title = L10n.text("No SSH keys found")
            } else if model.isLoadingKeys || model.keyErrorMessage == nil {
                title = L10n.text("Loading SSH keys…")
            } else {
                title = L10n.text("Unable to load SSH keys")
            }
            let emptyItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        } else {
            for key in model.recentKeys {
                menu.addItem(menuItem(for: key))
            }
        }

        menu.addItem(.separator())

        // Changeable label per HIG menus.md › Toggled items: "Consider
        // using a changeable label that describes an item's current
        // state."
        let windowItem = NSMenuItem(
            title: isMainWindowVisible() ? L10n.text("Hide Main Window") : L10n.text("Show Main Window"),
            action: #selector(toggleMainWindow),
            keyEquivalent: ""
        )
        windowItem.target = self
        menu.addItem(windowItem)

        let settingsItem = NSMenuItem(
            title: L10n.text("Settings…"),
            action: #selector(openSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        // No key equivalent: a status item menu's shortcuts only fire
        // while the menu is open, so a "⌘Q" glyph would advertise a
        // global shortcut that does not exist.
        let quitItem = NSMenuItem(
            title: L10n.text("Quit SSH Keys Manager"),
            action: #selector(quitApp),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func menuItem(for key: SSHKeyItem) -> NSMenuItem {
        let item = NSMenuItem(title: key.menuBarTitle, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        let publicKeyItem = NSMenuItem(
            title: L10n.text("Copy Public Key"),
            action: #selector(copyPublicKey(_:)),
            keyEquivalent: ""
        )
        publicKeyItem.target = self
        publicKeyItem.representedObject = MenuBarKeyCommand(key: key)
        publicKeyItem.isEnabled = key.publicKeyLine != nil
        submenu.addItem(publicKeyItem)

        let privateKeyItem = NSMenuItem(
            title: L10n.text("Copy Private Key"),
            action: #selector(copyPrivateKey(_:)),
            keyEquivalent: ""
        )
        privateKeyItem.target = self
        privateKeyItem.representedObject = MenuBarKeyCommand(key: key)
        privateKeyItem.isEnabled = key.privateKeyPath != nil
        submenu.addItem(privateKeyItem)

        item.submenu = submenu
        return item
    }

    @objc private func copyPublicKey(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? MenuBarKeyCommand else {
            return
        }

        Task {
            showCopyResult(await model.publicKeyCopyResult(for: command.key))
        }
    }

    @objc private func copyPrivateKey(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? MenuBarKeyCommand else {
            return
        }

        Task {
            showCopyResult(await model.privateKeyCopyResult(for: command.key))
        }
    }

    @objc private func toggleMainWindow() {
        if isMainWindowVisible() {
            hideApp()
        } else {
            showApp()
        }
    }

    @objc private func openSettings() {
        NSApp.activate()
        AppScenePresenter.shared.presentSettings()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

private final class MenuBarKeyCommand {
    let key: SSHKeyItem

    init(key: SSHKeyItem) {
        self.key = key
    }
}

private extension SSHKeyItem {
    var menuBarTitle: String {
        displayName
    }
}
