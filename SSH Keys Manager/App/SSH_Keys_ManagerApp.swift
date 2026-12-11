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
        // Single-window app (owner decision, phase 6 round 2): the main
        // window uses the single-window Window scene, so only one instance
        // can ever exist — openWindow-style creation is impossible, Dock
        // reopens focus the existing window, and macOS window restoration
        // cannot duplicate it (a WindowGroup restored three stale windows
        // at launch in the round-2 probe). The id "AppWindow" is retained
        // so the existing NSWindow frame autosave key ("...AppWindow-1")
        // keeps restoring users' window frame.
        Window("SSH Keys Manager", id: "AppWindow") {
            ContentView(model: model)
                .onAppear {
                    appDelegate.configureStatusItem(model: model)
                }
        }
        // The owner's startup guarantee (phase 6 round 3): the main window
        // — with the full toolbar — is visible at EVERY app start. The
        // default launch behavior is .automatic, which under macOS state
        // restoration (NSQuitAlwaysKeepsWindows) recreates only the
        // windows that were open at quit: a quit with the main window
        // closed, or a launch killed mid-restoration (which wedges the
        // window server's pending restore), left the relaunched app with
        // no main window at all — measured live. .presented makes the
        // scene open its window at launch unconditionally; the app
        // delegate's `guaranteeWindowsAtLaunch()` pass backs it up for the
        // wedged-restore case.
        .defaultLaunchBehavior(.presented)
        // No `.defaultSize` here: it is a WindowGroup modifier and is ignored
        // by the single-window Window scene (measured: the window sized to
        // the content's ideal 1225x1078 instead). The app delegate owns the
        // startup size explicitly — see `configureMainWindow`.
        .commands {
            SettingsCommands()
            KeysMenuCommands(model: model)
            ConfigMenuCommands(model: model)
            TabCommands(model: model)
        }

        Window(SettingsView.windowTitle, id: "settings") {
            SettingsView(model: model)
        }
        // The settings window is menu-opened only (owner decision, phase 6
        // round 3): .suppressed is the documented opt-out of macOS state
        // restoration resurrecting the window at launch. On this OS the
        // window server still snapshots and reopens it (measured live, and
        // `.isRestorable = false` does not stop it either), so the app
        // delegate's launch pass removes the resurrected window — see
        // `guaranteeWindowsAtLaunch()`; the modifier stays as the declared
        // intent for OS versions that honor it.
        .defaultLaunchBehavior(.suppressed)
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
        // Capture the scene-opener at menu-bar build time (Commands bodies
        // evaluate at launch, before any window appears — including a
        // launch where restoration delivers no main window, in which the
        // scene graph's onAppear hooks never run). See AppScenePresenter.
        AppScenePresenter.shared.install(openWindow)

        return CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                AppScenePresenter.shared.presentSettings()
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}

/// Bridges SwiftUI scene actions to the AppKit delegate layer. The
/// `openWindow` environment action exists only inside the scene graph, so
/// the Settings commands capture it here at launch; the delegate then
/// drives scenes from outside the graph — the launch pass presents the
/// main window when restoration did not, and the reopen path presents it
/// when no window exists. Measured live (phase 6 round 3): `openWindow`
/// works even while the window server's pending state restoration would
/// never deliver the window.
private final class AppScenePresenter {
    static let shared = AppScenePresenter()

    private var openWindow: OpenWindowAction?

    /// Set when the settings window is opened through the App menu this
    /// session. macOS window restoration (NSQuitAlwaysKeepsWindows)
    /// snapshots open windows in the window server and reopens them at the
    /// next launch regardless of the app's own restoration flags (measured
    /// live: `isRestorable = false` and `.defaultLaunchBehavior(.suppressed)`
    /// did not stop it), so the delegate's launch pass removes any settings
    /// window that appears without this flag — the settings window is
    /// menu-opened only, by design.
    private(set) var settingsWindowRequestedThisSession = false

    private init() {}

    func install(_ openWindow: OpenWindowAction) {
        self.openWindow = openWindow
    }

    func presentMainWindow() {
        openWindow?(id: "AppWindow")
    }

    func presentSettings() {
        settingsWindowRequestedThisSession = true
        openWindow?(id: "settings")
    }
}

/// Keys app menu: the SSH keys area's commands. Every action of the area —
/// toolbar, detail pane, row context menu — also lives here (HIG
/// the-menu-bar.md / context-menus.md: the menu bar lists all of the app's
/// commands), with identical enable states and read-only gating: mutations
/// of existing files (rename, edit comment, passphrase, delete) disable in
/// read-only mode; copying, duplicating (creates new files), generating
/// (creates new files), refreshing, and revealing stay available. Titles
/// are STABLE (the-menu-bar.md): one "Change Passphrase…" item even though
/// the detail button switches between Add/Change labels — the presented
/// sheet follows the selected key's state. No keyboard shortcuts were
/// added: the existing ⌘N/⌘R/⇧⌘R ride the KeysShortcutRouter's physical
/// key codes, and new shortcuts would need layout-independent matching
/// (owner's RussianWin layout).
private struct KeysMenuCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Keys") {
            Button("Generate New Key…") {
                model.activeKeySheet = .generateKey
            }
            .keyboardShortcut("n", modifiers: .command)
            // Sheets do not block the menu bar on macOS: while any sheet is
            // presented, the sheet-OPENING commands are inert (owner round 8
            // F1 ghost-sheet hole) — gating disabled rather than no-op so
            // the state stays visible in the menu.
            .disabled(model.hasActiveSheet)

            Divider()

            Button("Copy Public Key") {
                Task { await model.copySelectedPublicKey() }
            }
            .disabled(!model.canCopySelectedPublicKey)

            Button("Copy Private Key") {
                Task { await model.copySelectedPrivateKey() }
            }
            .disabled(!model.canCopySelectedPrivateKey)

            Button("Copy Fingerprint") {
                model.copySelectedFingerprint()
            }
            .disabled(!model.hasSelectedKey)

            Divider()

            // Sheet-presenting commands CAPTURE the selected key at action
            // time (owner round 8 F1): the sheet's case carries its target,
            // so a later filter change cannot retarget the sheet's
            // operation onto a different key.
            Button("Rename…") {
                if let key = model.selectedKey {
                    model.activeKeyDetailSheet = .rename(key)
                }
            }
            .disabled(!model.hasSelectedKey || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Edit Comment…") {
                if let key = model.selectedKey {
                    model.activeKeyDetailSheet = .editComment(key)
                }
            }
            .disabled(!model.canEditSelectedKeyComment || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Change Passphrase…") {
                if let key = model.selectedKey {
                    model.activeKeyDetailSheet = model.keyDetailSheetForPassphrase(for: key)
                }
            }
            .disabled(!model.canChangeSelectedKeyPassphrase || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Duplicate…") {
                if let key = model.selectedKey {
                    model.activeKeyDetailSheet = .duplicate(key)
                }
            }
            .disabled(!model.hasSelectedKey || model.hasActiveSheet)

            Button("Reveal Key in Finder") {
                model.revealSelectedKeyInFinder()
            }
            .disabled(!model.hasSelectedKey)

            Button("Delete…", role: .destructive) {
                if let key = model.selectedKey {
                    model.activeKeyDetailSheet = .delete(key)
                }
            }
            .disabled(!model.hasSelectedKey || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Divider()

            Button("Refresh Keys") {
                model.loadKeys()
            }
            .keyboardShortcut("r", modifiers: .command)

            Button("Reveal SSH Directory") {
                model.revealSSHDirectoryInFinder()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Divider()

            sortSection

            filterSection
        }
    }

    /// Sort order, checkmarked — mirrors the toolbar's `SortOrderMenu`
    /// (HIG: the sort control must also be reachable from the menu bar).
    private var sortSection: some View {
        ForEach(SSHKeySortOrder.allCases) { order in
            Toggle(order.title, isOn: Binding(
                get: { model.keySortOrder == order },
                set: { isSelected in
                    if isSelected {
                        model.keySortOrder = order
                    }
                }
            ))
        }
    }

    /// List filter, checkmarked — mirrors the toolbar's `SSHKeyFilterMenu`:
    /// All (default, owner decision PR #17 remark 2), Complete Pairs, Other
    /// Files, each with its live count.
    private var filterSection: some View {
        ForEach(SSHKeyListKind.allCases) { kind in
            Toggle("\(kind.title) (\(count(for: kind)))", isOn: Binding(
                get: { model.selectedKeyList == kind },
                set: { isSelected in
                    if isSelected {
                        model.selectedKeyList = kind
                    }
                }
            ))
        }
    }

    private func count(for kind: SSHKeyListKind) -> Int {
        switch kind {
        case .all:
            return model.keys.count + model.otherKeys.count
        case .completePairs:
            return model.keys.count
        case .otherKeys:
            return model.otherKeys.count
        }
    }
}

/// Config app menu: the SSH config area's commands, complete (HIG H1): Add,
/// Edit, Delete for the selected entry, refresh, reachability, and the sort
/// order. Every entry mutation writes to the existing config file, so Add /
/// Edit / Delete disable in read-only mode; refresh and reachability checks
/// are read-only-safe.
private struct ConfigMenuCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Config") {
            Button("Add Host Entry…") {
                model.activeConfigSheet = .add
            }
            .keyboardShortcut("n", modifiers: .command)
            // Identical states with every other Add Host entry point
            // (owner round 8 F3): the toolbar Add button gates on the
            // missing config file too, so the menu item does as well.
            .disabled(model.isConfigFileMissing || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Edit Host…") {
                if let entry = model.selectedConfigEntry {
                    model.activeConfigSheet = .edit(entry)
                }
            }
            .disabled(!model.hasSelectedConfigEntry || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Button("Delete Host…", role: .destructive) {
                if let entry = model.selectedConfigEntry {
                    model.activeConfigSheet = .delete(entry)
                }
            }
            .disabled(!model.hasSelectedConfigEntry || model.isReadOnlyModeEnabled || model.hasActiveSheet)

            Divider()

            Button("Refresh Config") {
                model.loadConfig()
            }
            .keyboardShortcut("r", modifiers: .command)

            Button("Check Host Reachability") {
                model.checkConfigHostReachability()
            }

            Divider()

            ForEach(SSHConfigSortOrder.allCases) { order in
                Toggle(order.title, isOn: Binding(
                    get: { model.configSortOrder == order },
                    set: { isSelected in
                        if isSelected {
                            model.configSortOrder = order
                        }
                    }
                ))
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.guaranteeWindowsAtLaunch()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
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

        DispatchQueue.main.async { [weak self] in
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

/// Keeps the closed-menu enable state of the read-only gated commands in sync
/// with the model. SwiftUI Commands re-read their menu content only when a
/// menu opens (or the scene graph rebuilds), so a closed menu item keeps the
/// state of the last evaluation; this writes the live state instead. The model
/// is shared by every window and scene, so this works regardless of which one
/// is focused. Open menus and clicks keep using SwiftUI's own live evaluation.
///
/// The gating follows the model's mutation rules, not the old phase-2 note:
/// generating a new key file is allowed in read-only mode (it creates a new
/// file; `generateKey` runs without write access), so "Generate New Key…" is
/// always enabled. Every command that mutates an EXISTING file tracks the
/// read-only flag: "Add Host Entry…", "Rename…", "Edit Comment…", "Change
/// Passphrase…", "Delete…" (keys), "Edit Host…", "Delete Host…" (config).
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
        let canMutateExistingFiles = !model.isReadOnlyModeEnabled

        // Every read-only-gated menu item (HIG H1 added the selected-key
        // and selected-host groups): SwiftUI Commands re-read their content
        // only when a menu opens, so the closed menu keeps the state of the
        // last evaluation — this writes the live state instead. Items whose
        // enable state also depends on the selection (Rename…, Edit
        // Comment…, Change Passphrase…, Delete…) get the read-only state
        // here; their selection-dependent refinement happens when the menu
        // opens and SwiftUI re-evaluates. Duplicate… and Generate New Key…
        // create new files and never gate on read-only.
        for (title, isEnabled) in [
            ("Generate New Key…", true),
            ("Add Host Entry…", canMutateExistingFiles),
            ("Rename…", canMutateExistingFiles),
            ("Edit Comment…", canMutateExistingFiles),
            ("Change Passphrase…", canMutateExistingFiles),
            ("Delete…", canMutateExistingFiles),
            ("Edit Host…", canMutateExistingFiles),
            ("Delete Host…", canMutateExistingFiles),
        ] {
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

/// Routes the keyboard shortcuts of the app menus at the application level.
/// A SwiftUI CommandMenu registers its keyboard shortcuts only after the menu
/// has been opened once, so on a freshly launched app the shortcuts of a
/// never-opened menu do nothing — even though AppKit matches the closed
/// items. The router reads the shared model directly, so the shortcuts work
/// in every menu and window-focus state (including while the settings window
/// is key) with the live values. ⌥⌘S (the system sidebar-collapse shortcut)
/// is swallowed here: the sidebar never hides (owner decision, round 6), so
/// the shortcut has no action and AppKit's collapse path is blocked.
///
/// ⌘N and ⌘R act on the ACTIVE area, matching the menu items that display
/// them on both areas: ⌘N opens the active area's "New" command — Generate
/// New Key on the Keys tab, Add Host Entry on the Config tab — and never
/// switches tabs; in read-only mode the key-area sheet still opens (creating
/// a new key file is allowed), while the config command is inert because
/// adding a host writes to the existing config file. ⌘R reloads the active
/// area's data; both loads are read-only-safe. ⇧⌘R reveals the SSH directory.
private final class KeysShortcutRouter {
    private static var monitor: Any?

    static func installIfNeeded(model: AppModel) {
        guard monitor == nil else {
            return
        }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // The sidebar is a permanent content column (owner decision
            // 2026-12-09, round 6): the system sidebar-collapse shortcut
            // (⌥⌘S) is swallowed so no collapse path remains. The toggle
            // button is removed and no menu item exists, so this shortcut is
            // the only remaining delivery path. Matched on the modifier
            // SUBSET plus the PHYSICAL key code: device-dependent bits (e.g.
            // nonCoalesced) ride along on some key events, and the option
            // modifier changes the reported character on some keyboard
            // layouts (e.g. "ы" on the Russian layout), so the character
            // string cannot be trusted here.
            if modifiers.contains(.command), modifiers.contains(.option),
               event.keyCode == 1, // kVK_ANSI_S
               !modifiers.contains(.shift), !modifiers.contains(.control) {
                return nil
            }

            // ⌘N, ⌘R and ⇧⌘R are matched on the PHYSICAL key code, never the
            // character string: on a non-Latin keyboard layout (e.g.
            // RussianWin) the character reported for the same physical key
            // is Cyrillic, so a character match would MISS the event, hand
            // it to AppKit's menu key-equivalent walk, and the duplicate ⌘N
            // menu items (Keys > Generate New Key… and Config > Add Host
            // Entry…) would resolve it to the wrong area's command — the
            // round-9 regression (⌘N opening Add Host on the Keys tab,
            // reproduced live under RussianWin). The modifier check is a
            // SUBSET test, not exact equality: device-dependent bits are
            // stripped above and other device-independent bits (e.g.
            // .function) ride along on some keyboards.
            let isCommand = modifiers.contains(.command)
            let hasShift = modifiers.contains(.shift)
            let hasOption = modifiers.contains(.option)
            let hasControl = modifiers.contains(.control)

            if isCommand, !hasShift, !hasOption, !hasControl,
               event.keyCode == 45 { // kVK_ANSI_N
                // The router runs BEFORE AppKit's menu key-equivalent
                // walk, so the menu items' own .disabled state never
                // gates the keyboard path (round 9 G1): the router must
                // apply the same rules itself — no second sheet while
                // one is open (round 8 F1's ghost-sheet morph), and the
                // config branch respects the missing-config gate that
                // the toolbar and menu item already enforce (round 8 F3).
                guard !model.hasActiveSheet else {
                    return nil
                }

                switch model.selectedTab {
                case .keys:
                    model.activeKeySheet = .generateKey
                case .config:
                    guard !model.isReadOnlyModeEnabled, !model.isConfigFileMissing else {
                        return nil
                    }
                    model.activeConfigSheet = .add
                }
                return nil
            }

            if isCommand, !hasOption, !hasControl,
               event.keyCode == 15 { // kVK_ANSI_R
                if hasShift {
                    model.revealSSHDirectoryInFinder()
                } else {
                    switch model.selectedTab {
                    case .keys:
                        model.loadKeys()
                    case .config:
                        model.loadConfig()
                    }
                }
                return nil
            }

            return event
        }
    }
}
