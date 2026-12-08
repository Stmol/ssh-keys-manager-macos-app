//
//  SSH_Keys_ManagerApp.swift
//  SSH Keys Manager
//
//  Created by Stmol on 22.04.2026.
import AppKit
import SwiftUI

@main
struct SSH_Keys_ManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .onAppear {
                    appDelegate.configureStatusItem(model: model)
                }
        }
        .defaultSize(width: 960, height: 660)
        .commands {
            SettingsCommands()
            NewWindowCommands()
            KeysMenuCommands(model: model)
            ConfigMenuCommands(model: model)
            TabCommands(model: model)
        }

        Window(SettingsView.windowTitle, id: "settings") {
            SettingsView(model: model)
        }
    }
}

/// The SwiftUI Settings scene creates a fixed-size window whose style mask the
/// scene reasserts (windowResizability and content size caps are ignored), so
/// the settings window is a standard Window scene opened through the App menu's
/// Settings item; the app delegate caps its width, persists its frame, and
/// sizes a fresh window to about two thirds of the form content height.
private struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                openWindow(id: "settings")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}

/// The system File > New Window item owns ⌘N by default; this phase assigns
/// ⌘N to Keys > Generate New Key…, so the File menu item is re-created here
/// without a shortcut, keeping the command in the menu.
private struct NewWindowCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Window") {
                openWindow(id: "AppWindow")
            }
        }
    }
}

/// Keys app menu: the SSH keys area's commands. The read-only flag is read
/// from the shared model on every menu evaluation, so the gating does not
/// depend on which window or scene is focused.
private struct KeysMenuCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Keys") {
            Button("Generate New Key…") {
                model.activeKeySheet = .generateKey
            }
            .keyboardShortcut("n", modifiers: .command)
            .disabled(model.isReadOnlyModeEnabled)

            Button("Refresh Keys") {
                model.loadKeys()
            }
            .keyboardShortcut("r", modifiers: .command)

            Button("Reveal SSH Directory") {
                model.revealSSHDirectoryInFinder()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
        }
    }
}

/// Config app menu: the SSH config area's commands.
private struct ConfigMenuCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Config") {
            Button("Add Host Entry…") {
                model.activeConfigSheet = .add
            }
            .disabled(model.isReadOnlyModeEnabled)

            Button("Refresh Config") {
                model.loadConfig()
            }

            Button("Check Host Reachability") {
                model.checkConfigHostReachability()
            }
        }
    }
}

/// Numbered window-area commands in the View menu (system Show Toolbar and
/// tab bar items stay untouched above them).
private struct TabCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            ForEach(AppTab.allCases) { tab in
                Button("Show \(tab.title)") {
                    model.selectedTab = tab
                }
                .keyboardShortcut(tab.keyboardShortcut, modifiers: .command)
            }
        }
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenuController: StatusMenuController?
    private weak var model: AppModel?
    private var hasConfiguredSettingsWindow = false

    func configureStatusItem(model: AppModel) {
        self.model = model
        syncStatusItemWithPreference()
        installWindowDelegates()
        ReadOnlyMenuValidation.installIfNeeded(model: model)
        KeysShortcutRouter.installIfNeeded(model: model)
    }

    @MainActor
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        model?.isMinimizeToMenuBarEnabled != true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResize(_:)),
            name: NSWindow.didResizeNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showsMenuBarItemDidChange(_:)),
            name: .appShowsMenuBarItemDidChange,
            object: nil
        )
    }

    @objc private func showsMenuBarItemDidChange(_ notification: Notification) {
        syncStatusItemWithPreference()
    }

    private func syncStatusItemWithPreference() {
        guard let model else {
            return
        }

        if model.showsMenuBarItem {
            let showApp: () -> Void = { [weak self] in
                self?.showAppWindow()
            }

            if let statusMenuController {
                statusMenuController.update(model: model, showApp: showApp)
            } else {
                statusMenuController = StatusMenuController(model: model, showApp: showApp)
            }
        } else if let statusMenuController {
            statusMenuController.removeFromStatusBar()
            self.statusMenuController = nil
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showAppWindow()
        return true
    }

    @objc private func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window.title == SettingsView.windowTitle else {
            return
        }

        capSettingsWindowWidth(window)
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard notification.object is NSWindow else {
            return
        }

        installWindowDelegates()
    }

    private func installWindowDelegates() {
        for window in NSApp.windows where canControlMinimizeBehavior(for: window) {
            let miniaturizeButton = window.standardWindowButton(.miniaturizeButton)
            miniaturizeButton?.target = self
            miniaturizeButton?.action = #selector(miniaturizeButtonClicked(_:))
        }

        for window in NSApp.windows where window.title == SettingsView.windowTitle {
            configureSettingsWindow(window)
        }
    }

    /// Window scenes leave frameAutosaveName empty and reset contentMaxSize to
    /// unbounded on every layout pass. On the window's first appearance: apply
    /// the width cap, turn on NSWindow frame autosaving (which also restores a
    /// previously saved frame), and on a fresh window without a saved frame
    /// size it to about two thirds of the form content height, clamped to the
    /// visible screen. Later resizes only re-assert the width cap, because
    /// re-calling setFrameAutosaveName mid-session would restore the last
    /// saved frame and fight the user's drag.
    private func configureSettingsWindow(_ window: NSWindow) {
        capSettingsWindowWidth(window)

        guard !hasConfiguredSettingsWindow else {
            return
        }

        hasConfiguredSettingsWindow = true

        let autosaveKey = "NSWindow Frame \(SettingsWindowMetrics.frameAutosaveName)"
        let hasSavedFrame = UserDefaults.standard.object(forKey: autosaveKey) != nil
        window.setFrameAutosaveName(SettingsWindowMetrics.frameAutosaveName)

        if hasSavedFrame {
            return
        }

        applyInitialSettingsWindowSize(to: window)
    }

    private func applyInitialSettingsWindowSize(to window: NSWindow) {
        guard let screen = window.screen else {
            return
        }

        let frame = window.frame
        let chromeHeight = frame.height - window.contentRect(forFrameRect: frame).height
        let visibleContentHeight = screen.visibleFrame.height - chromeHeight
        let formContentHeight = settingsFormContentHeight(in: window) ?? visibleContentHeight
        let initialContentHeight = min(
            (formContentHeight * SettingsWindowMetrics.initialHeightFraction).rounded(),
            visibleContentHeight
        )

        window.setFrame(
            NSRect(
                x: frame.minX,
                y: frame.maxY - (initialContentHeight + chromeHeight),
                width: SettingsWindowMetrics.maxWidth,
                height: initialContentHeight + chromeHeight
            ),
            display: true
        )
    }

    /// The form is hosted in a scroll view; its document view's height is the
    /// full form content height at the window's current width.
    private func settingsFormContentHeight(in window: NSWindow) -> CGFloat? {
        guard let contentView = window.contentView,
              let scrollView = firstScrollView(in: contentView) else {
            return nil
        }

        return scrollView.documentView?.frame.height
    }

    private func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView {
            return scrollView
        }

        for subview in view.subviews {
            if let scrollView = firstScrollView(in: subview) {
                return scrollView
            }
        }

        return nil
    }

    /// Re-asserts the settings width cap; vertical resizing stays unlimited.
    private func capSettingsWindowWidth(_ window: NSWindow) {
        window.contentMaxSize = NSSize(
            width: SettingsWindowMetrics.maxWidth,
            height: .greatestFiniteMagnitude
        )

        guard let contentSize = window.contentView?.frame.size,
              contentSize.width > SettingsWindowMetrics.maxWidth else {
            return
        }

        window.setContentSize(
            NSSize(
                width: SettingsWindowMetrics.maxWidth,
                height: contentSize.height
            )
        )
    }

    private func canControlMinimizeBehavior(for window: NSWindow) -> Bool {
        window.styleMask.contains(.miniaturizable) && !(window is NSPanel)
    }

    private func showAppWindow() {
        NSApp.setActivationPolicy(.regular)

        DispatchQueue.main.async { [weak self] in
            self?.presentAppWindow()
        }
    }

    private func presentAppWindow() {
        if let window = NSApp.windows.first(where: canControlMinimizeBehavior(for:)) {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }

            window.makeKeyAndOrderFront(nil)
        }

        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func hideWindowToMenuBar(_ window: NSWindow) {
        window.orderOut(nil)
        NSApp.hide(nil)
        NSApp.setActivationPolicy(.accessory)
    }

    @MainActor
    @objc private func miniaturizeButtonClicked(_ sender: NSButton) {
        guard let window = sender.window else {
            return
        }

        guard model?.isMinimizeToMenuBarEnabled == true else {
            window.miniaturize(nil)
            return
        }

        hideWindowToMenuBar(window)
    }
}

/// Keeps the closed-menu enable state of the read-only gated commands in sync
/// with the model. SwiftUI Commands re-read their menu content only when a
/// menu opens (or the scene graph rebuilds), so a closed menu item keeps the
/// state of the last evaluation; this writes the live state instead. The model
/// is shared by every window and scene, so this works regardless of which one
/// is focused. Open menus and clicks keep using SwiftUI's own live evaluation.
private final class ReadOnlyMenuValidation {
    private static var isInstalled = false

    private let model: AppModel

    private init(model: AppModel) {
        self.model = model
    }

    static func installIfNeeded(model: AppModel) {
        guard !isInstalled else {
            return
        }

        isInstalled = true
        ReadOnlyMenuValidation(model: model).observe()
    }

    private func observe() {
        withObservationTracking {
            _ = model.isReadOnlyModeEnabled
        } onChange: {
            Task { @MainActor in
                self.observe()
                self.apply()
            }
        }
        apply()
    }

    private func apply() {
        let isEnabled = !model.isReadOnlyModeEnabled

        for title in ["Generate New Key…", "Add Host Entry…"] {
            firstMenuItem(titled: title)?.isEnabled = isEnabled
        }
    }

    private func firstMenuItem(titled title: String, in menu: NSMenu? = NSApp.mainMenu) -> NSMenuItem? {
        guard let menu else {
            return nil
        }

        for item in menu.items {
            if item.title == title {
                return item
            }

            if item.hasSubmenu, let found = firstMenuItem(titled: title, in: item.submenu) {
                return found
            }
        }

        return nil
    }
}

/// Routes the keyboard shortcuts of the Keys app menu at the application
/// level. A SwiftUI CommandMenu registers its keyboard shortcuts only after
/// the menu has been opened once, so on a freshly launched app the shortcuts
/// of a never-opened menu do nothing — even though AppKit matches the closed
/// items. The router reads the shared model directly, so the shortcuts work
/// in every menu and window-focus state and honor read-only mode with the
/// live value. The menu items keep their shortcuts for display, their
/// open-menu state, and click dispatch.
private final class KeysShortcutRouter {
    private static var monitor: Any?

    static func installIfNeeded(model: AppModel) {
        guard monitor == nil else {
            return
        }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard modifiers == .command || modifiers == [.command, .shift],
                  let character = event.charactersIgnoringModifiers?.lowercased() else {
                return event
            }

            switch (modifiers, character) {
            case (.command, "n"):
                guard !model.isReadOnlyModeEnabled else {
                    return nil
                }
                model.activeKeySheet = .generateKey
            case (.command, "r"):
                model.loadKeys()
            case ([.command, .shift], "r"):
                model.revealSSHDirectoryInFinder()
            default:
                return event
            }

            return nil
        }
    }
}
