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
        }

        Window(SettingsView.windowTitle, id: "settings") {
            SettingsView(model: model)
        }
        .defaultSize(
            width: SettingsWindowMetrics.maxWidth,
            height: SettingsWindowMetrics.idealHeight
        )
    }
}

/// The SwiftUI Settings scene creates a fixed-size window whose style mask the
/// scene reasserts (windowResizability and content size caps are ignored), so
/// the settings window is a standard Window scene, resizable between the
/// content size caps, opened through the App menu's Settings item.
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

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenuController: StatusMenuController?
    private weak var model: AppModel?
    private var hasAppliedIdealSettingsWindowSize = false

    func configureStatusItem(model: AppModel) {
        self.model = model
        syncStatusItemWithPreference()
        installWindowDelegates()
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

        enforceSettingsWindowSizeCaps(for: window)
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
            enforceSettingsWindowSizeCaps(for: window)
        }
    }

    /// Window scenes enforce the content's minimum size but reset the maximum to
    /// unbounded on every layout pass; re-assert the settings caps after each
    /// resize so drags stop at the cap, and clamp any over-cap size. A fresh
    /// window (no autosaved frame yet) opens at the scene-derived minimum
    /// height, so give it the standard settings proportions once.
    private func enforceSettingsWindowSizeCaps(for window: NSWindow) {
        window.contentMaxSize = NSSize(
            width: SettingsWindowMetrics.maxWidth,
            height: SettingsWindowMetrics.maxHeight
        )

        let autosaveName = window.frameAutosaveName
        let hasSavedFrame = !autosaveName.isEmpty
            && UserDefaults.standard.object(forKey: "NSWindow Frame \(autosaveName)") != nil

        if !hasAppliedIdealSettingsWindowSize && !hasSavedFrame {
            hasAppliedIdealSettingsWindowSize = true
            window.setContentSize(
                NSSize(
                    width: SettingsWindowMetrics.maxWidth,
                    height: SettingsWindowMetrics.idealHeight
                )
            )
            return
        }

        guard let contentSize = window.contentView?.frame.size,
              contentSize.width > SettingsWindowMetrics.maxWidth
                  || contentSize.height > SettingsWindowMetrics.maxHeight else {
            return
        }

        window.setContentSize(
            NSSize(
                width: min(contentSize.width, SettingsWindowMetrics.maxWidth),
                height: min(contentSize.height, SettingsWindowMetrics.maxHeight)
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
