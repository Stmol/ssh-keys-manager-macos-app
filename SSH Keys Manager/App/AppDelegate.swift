import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenuController: StatusMenuController?
    private weak var model: AppModel?
    private var hasConfiguredSettingsWindow = false
    private var hasConfiguredMainWindow = false

    override init() {
        super.init()

        // Root fix for the launch-window class of bugs (phase 6 round 3):
        // opt this app out of macOS window-state restoration by setting
        // NSQuitAlwaysKeepsWindows in the app's own defaults domain — it
        // overrides the user's global "Close windows when quitting"
        // preference for this app only. With restoration off, the window
        // server never snapshots this app's windows at quit, so relaunches
        // are deterministic: the main window opens through
        // .defaultLaunchBehavior(.presented) with its autosaved frame, and
        // the settings window cannot be resurrected. Measured live with
        // the global preference ON: the server resurrects the settings
        // window at every launch after it was open at quit — and no
        // window-level or scene-level flag stops it (isRestorable = false,
        // .defaultLaunchBehavior(.suppressed), NSWindow.close(),
        // dismissWindow(id:) and orderOut all fail or no-op on the
        // resurrected window, which lives below SwiftUI's scene
        // bookkeeping) — and a launch killed mid-restoration wedges the
        // window server's pending restore so no window opens at all.
        // Window-frame persistence is unaffected: it goes through the
        // NSWindow frame autosave in `configureMainWindow`, not through
        // session restoration.
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    func configureStatusItem(model: AppModel) {
        self.model = model
        syncStatusItemWithPreference()
        installWindowDelegates()
        ReadOnlyMenuValidation.installIfNeeded(model: model)
        KeysShortcutRouter.installIfNeeded(model: model)
        SidebarCollapseGuard.install(sharedSidebarWidthProvider: { [weak model] in
            model?.sidebarWidth ?? AppModel.sidebarIdealColumnWidth
        })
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

        // Startup window guarantees (phase 6 round 3): see
        // `guaranteeWindowsAtLaunch()`. Two passes — the second catches a
        // slow or wedged window-server restoration completing late
        // (measured live: a pending restoration can leave the app
        // windowless indefinitely after a launch was killed mid-restore).
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.guaranteeWindowsAtLaunch()
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            self?.guaranteeWindowsAtLaunch()
        }
    }

    /// Startup window guarantees (owner requirement, phase 6 round 3): at
    /// every app start the main window — with the full toolbar — must be
    /// visible. The root opt-out is the NSQuitAlwaysKeepsWindows write in
    /// init() — with restoration off, relaunches are deterministic and the
    /// cases below cannot arise on a steady-state launch. This pass remains
    /// as the safety net for the one upgrade launch that inherits a stale
    /// pre-fix window-server snapshot (and for any OS version that ignores
    /// the opt-out):
    ///
    /// 1. macOS state restoration (NSQuitAlwaysKeepsWindows) recreates ONLY
    ///    the windows that were open at quit. A quit with the main window
    ///    closed (possible in menu-bar mode, where the app keeps running
    ///    windowless) — or a launch killed mid-restoration, which wedges
    ///    the window server's pending restore — leaves the relaunched app
    ///    with NO main window at all, and the Dock reopen path cannot
    ///    create one (it only presents existing windows). Measured live
    ///    with instrumented launches.
    /// 2. The same restoration reopens the settings window whenever it was
    ///    open at quit. That is not intended: the settings window is
    ///    menu-opened only. No app-side flag stops the window server's
    ///    snapshot (measured live: `isRestorable = false`,
    ///    `.defaultLaunchBehavior(.suppressed)`, NSWindow.close() and
    ///    dismissWindow(id:) all fail or no-op on the resurrected window),
    ///    so the pass hides it with orderOut.
    ///
    /// Idempotent; scheduled twice after launch. The settings pass waits
    /// for the main window to exist first, so the app is never left
    /// windowless (which would end the session when
    /// `applicationShouldTerminateAfterLastWindowClosed` says so).
    private func guaranteeWindowsAtLaunch() {
        if let mainWindow = NSApp.windows.first(where: isMainWindow) {
            if !mainWindow.isVisible {
                showAppWindow()
            }
            closeUnrequestedSettingsWindow()
        } else {
            AppScenePresenter.shared.presentMainWindow()
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.closeUnrequestedSettingsWindow()
            }
        }
    }

    private func closeUnrequestedSettingsWindow() {
        guard !AppScenePresenter.shared.settingsWindowRequestedThisSession else {
            return
        }

        for window in NSApp.windows where window.title == SettingsView.windowTitle {
            // The window server resurrects this window BELOW SwiftUI's scene
            // bookkeeping, so the scene-native dismissWindow and NSWindow
            // .close() both no-op on it (measured live: both leave the
            // window listed on screen, close() even with the window
            // delegate detached). orderOut has no delegate path to veto,
            // so it is the one channel that reaches the window at all; the
            // NSQuitAlwaysKeepsWindows opt-out in init() means this can
            // only happen on the single launch that upgrades away from a
            // stale pre-fix snapshot — the app-side window is hidden, and
            // because the scene graph never presented it this session, a
            // later Settings… command presents a fresh window through the
            // scene.
            window.orderOut(nil)
        }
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
        dimSettingsWindowButtons(window)
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard notification.object is NSWindow else {
            return
        }

        installWindowDelegates()
    }

    private func installWindowDelegates() {
        // The minimize-to-menu-bar interception is the MAIN window's flow
        // only (HIG M4): the settings window's miniaturize button is
        // disabled instead, so it must never take this path.
        for window in NSApp.windows where isMainWindow(window) {
            let miniaturizeButton = window.standardWindowButton(.miniaturizeButton)
            miniaturizeButton?.target = self
            miniaturizeButton?.action = #selector(miniaturizeButtonClicked(_:))
        }

        for window in NSApp.windows where isMainWindow(window) {
            configureMainWindow(window)
        }

        for window in NSApp.windows where window.title == SettingsView.windowTitle {
            configureSettingsWindow(window)
        }
    }

    /// The single-window app's main window. Its title follows the active tab
    /// ("SSH Keys" / "SSH Config"), so it is identified by exclusion: a
    /// controllable standard window that is not the settings window.
    private func isMainWindow(_ window: NSWindow) -> Bool {
        window.title != SettingsView.windowTitle && canControlMinimizeBehavior(for: window)
    }

    /// Startup geometry for the main window (phase 6 round 3). The Window
    /// scene ignores `.defaultSize` (a WindowGroup modifier) and otherwise
    /// sizes the window to the content's ideal size (measured: 1225x1078),
    /// while macOS window restoration (NSQuitAlwaysKeepsWindows) hands back
    /// whatever frame the previous login-session window had — neither is a
    /// deliberate startup size. This gives the window its own frame autosave
    /// (so relaunches return to the user's frame) and, on a true first
    /// launch with no saved frame, sizes it to the design's default
    /// 960x660 centered on the visible screen. Restoration is disabled so
    /// the window server does not fight the autosave and so a settings
    /// window left open at quit is not resurrected at launch.
    private func configureMainWindow(_ window: NSWindow) {
        guard !hasConfiguredMainWindow else {
            return
        }

        hasConfiguredMainWindow = true
        // The window server snapshots and restores windows regardless of
        // this flag (measured live, phase 6 round 3); the startup guarantees
        // are enforced by `guaranteeWindowsAtLaunch()`. The flag still
        // opts this window out of the app-side cooperative restoration
        // path, whose frame would fight the autosave below.
        window.isRestorable = false

        let autosaveKey = "NSWindow Frame \(MainWindowMetrics.frameAutosaveName)"
        let hasSavedFrame = UserDefaults.standard.object(forKey: autosaveKey) != nil
        window.setFrameAutosaveName(MainWindowMetrics.frameAutosaveName)

        if hasSavedFrame {
            return
        }

        applyInitialMainWindowSize(to: window)
    }

    /// Centers a 960x660 frame (the design's window minimum and default,
    /// docs/design/02-design-system.md section 9) on the visible screen.
    private func applyInitialMainWindowSize(to window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else {
            return
        }

        let frame = window.frame
        let chromeHeight = frame.height - window.contentRect(forFrameRect: frame).height
        let target = NSRect(
            x: screen.visibleFrame.midX - MainWindowMetrics.defaultSize.width / 2,
            y: screen.visibleFrame.midY - (MainWindowMetrics.defaultSize.height + chromeHeight) / 2,
            width: MainWindowMetrics.defaultSize.width,
            height: MainWindowMetrics.defaultSize.height + chromeHeight
        )

        window.setFrame(target, display: true)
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
        dimSettingsWindowButtons(window)

        guard !hasConfiguredSettingsWindow else {
            return
        }

        hasConfiguredSettingsWindow = true
        // The settings window opens only through the App menu / Cmd-comma.
        // macOS window restoration (NSQuitAlwaysKeepsWindows) reopens it
        // at launch whenever it was open at quit — and this flag does NOT
        // stop the window server's snapshot (measured live, phase 6 round
        // 3), so `guaranteeWindowsAtLaunch()` closes the resurrected window
        // instead. The flag opts out of the app-side cooperative path.
        window.isRestorable = false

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

    /// Dims the settings window's minimize and zoom buttons (HIG M4,
    /// settings.md: "Dim a settings window's minimize and maximize
    /// buttons"). The window's width is already capped, so zoom is inert;
    /// dimming shows that. Disable — never hide — so the traffic-light
    /// row keeps its shape. The buttons are re-asserted on every resize
    /// alongside the width cap, because the scene resets window
    /// properties on layout passes.
    private func dimSettingsWindowButtons(_ window: NSWindow) {
        for button in [.miniaturizeButton, .zoomButton] as [NSWindow.ButtonType] {
            guard let standardButton = window.standardWindowButton(button),
                  standardButton.isEnabled else {
                continue
            }

            standardButton.isEnabled = false
        }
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

        Task { [weak self] in
            self?.presentAppWindow()
        }
    }

    private func presentAppWindow() {
        // The main window is THE app window: prefer it over the settings
        // window, and create it when it does not exist (a relaunch whose
        // restoration delivered no main window). Otherwise Dock reopens and
        // the menu bar item's Show App would be dead ends in a windowless
        // app (phase 6 round 3).
        if let window = NSApp.windows.first(where: isMainWindow) {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }

            window.makeKeyAndOrderFront(nil)
        } else {
            AppScenePresenter.shared.presentMainWindow()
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

extension Notification.Name {
    static let appShowsMenuBarItemDidChange = Notification.Name("AppShowsMenuBarItemDidChange")
}
