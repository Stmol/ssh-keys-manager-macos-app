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

/// Keys app menu: the SSH keys area's commands. Generating a new key file
/// stays available in read-only mode: it creates a new file instead of
/// modifying an existing one (`AppModel.generateKey` runs a key mutation
/// that does not require write access). The copy commands act on the
/// selected key and are read-only-safe. Refresh and Reveal are read-only-safe.
private struct KeysMenuCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Keys") {
            Button("Generate New Key…") {
                model.activeKeySheet = .generateKey
            }
            .keyboardShortcut("n", modifiers: .command)

            Divider()

            Button("Copy Public Key") {
                Task { await model.copySelectedPublicKey() }
            }
            .disabled(model.selectedKey?.publicKeyPath == nil)

            Button("Copy Private Key") {
                Task { await model.copySelectedPrivateKey() }
            }
            .disabled(model.selectedKey?.privateKeyPath == nil)

            Button("Copy Fingerprint") {
                model.copySelectedFingerprint()
            }
            .disabled(model.selectedKey == nil)

            Divider()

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

/// Config app menu: the SSH config area's commands. Adding a host entry
/// writes to the existing config file, so it stays disabled in read-only
/// mode (`AppModel.addConfigHost` runs a config mutation that requires
/// write access). Refresh and reachability checks are read-only-safe.
private struct ConfigMenuCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Config") {
            Button("Add Host Entry…") {
                model.activeConfigSheet = .add
            }
            .keyboardShortcut("n", modifiers: .command)
            .disabled(model.isReadOnlyModeEnabled)

            Button("Refresh Config") {
                model.loadConfig()
            }
            .keyboardShortcut("r", modifiers: .command)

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
        SidebarCollapseGuard.install()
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
///
/// The gating follows the model's mutation rules, not the old phase-2 note:
/// generating a new key file is allowed in read-only mode (it creates a new
/// file; `generateKey` runs without write access), so "Generate New Key…" is
/// always enabled. "Add Host Entry…" mutates the existing config file, so it
/// tracks the read-only flag.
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

        for (title, isEnabled) in [
            ("Generate New Key…", true),
            ("Add Host Entry…", canMutateExistingFiles),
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

/// Blocks the sidebar item's AppKit collapse path (owner decision 2026-12-09,
/// round 6: the sidebar is a permanent content column, not a navigation
/// sidebar). The SwiftUI layer removes the toolbar toggle and the shortcut
/// router swallows the system sidebar shortcut; this guard closes the last
/// remaining path — dragging the divider past the minimum width, which
/// NSSplitViewController treats as a collapse request. Without it the column
/// could be collapsed with no way back, because the restore toggle is gone
/// by design. Re-asserted on split-view resizes and window focus, since the
/// SwiftUI bridge may reconfigure its items when tabs switch or content
/// re-renders.
/// Transparent, cursor-only overlay pinned to the split divider — the
/// second, tracking-area-based resize-cursor channel.
///
/// On this OS the native divider's resize cursor comes through AppKit's
/// per-window cursor-rect channel, which SwiftUI-hosted windows only
/// rebuild on a mouseDown, a key-window change, or an explicit
/// invalidateCursorRects (the known macOS 15+ case: the hosting view
/// manages the pointer itself, so content that attaches later has a dead
/// AppKit-rect cursor until the first click — SO 79774260, ghostty #3257,
/// nsh #1512). The collapse guard covers that gap with its reassert timer
/// and invalidateCursorRects calls; this overlay adds a channel that is
/// immune to the rect race entirely — mouseEntered sets the cursor
/// through AppKit tracking, no cursor rects involved.
///
/// The overlay is event-transparent — hitTest returns nil, so divider
/// dragging, hover tracking, and accessibility are untouched.
private final class DividerCursorView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        // .inVisibleRect keeps the area covering the view as its frame is
        // moved to follow the divider.
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
        )
    }

    required init?(coder: NSCoder) {
        fatalError("DividerCursorView is created in code only")
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.resizeLeftRight.set()
    }

    override func mouseExited(with event: NSEvent) {
        // Only downgrade our own cursor: a text field under the pointer may
        // already have set its I-beam during the same transition.
        if NSCursor.current === NSCursor.resizeLeftRight {
            NSCursor.arrow.set()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // The tracking area can (re)register while the mouse already sits
        // inside the band; no mouseEntered fires for it, so re-assert the
        // resize cursor (the nsh remember-and-re-assert pattern).
        if window?.isKeyWindow == true,
           NSCursor.current !== NSCursor.resizeLeftRight,
           mouseInside() {
            NSCursor.resizeLeftRight.set()
        }
    }

    private func mouseInside() -> Bool {
        guard let window else {
            return false
        }
        let inWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        return NSPointInRect(inWindow, visibleRect)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

private final class SidebarCollapseGuard {
    private static var observers: [NSObjectProtocol] = []
    private static var isApplying = false
    private static var reassertTimer: Timer?
    private static var observedWidths: [ObjectIdentifier: CGFloat] = [:]
    private static var attachmentSignatures: [ObjectIdentifier: String] = [:]

    static func install() {
        guard observers.isEmpty else {
            return
        }

        reassertTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            apply(settledOnly: true)
        }
        if let reassertTimer {
            RunLoop.main.add(reassertTimer, forMode: .common)
        }
        apply()
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSSplitView.didResizeSubviewsNotification,
            object: nil,
            queue: .main
        ) { _ in
            apply()
        })
        observers.append(center.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { _ in
            apply()
        })
    }

    /// The sidebars are content columns (Mail message-list pattern), never
    /// navigation sidebars, so they must not be collapsible. SwiftUI's
    /// NavigationSplitView exposes no API to forbid collapsing, so this walks
    /// the bridged NSSplitViews and turns off collapse on their AppKit
    /// items. Reasserted on resize and window activation in case the bridge
    /// recreates items; guarded against reentry because uncollapsing an
    /// item posts resize notifications synchronously.
    static func apply(settledOnly: Bool = false) {
        guard !isApplying else {
            return
        }
        isApplying = true
        defer {
            isApplying = false
        }

        var seenSignatures: [ObjectIdentifier: String] = [:]
        var seenWidths: [ObjectIdentifier: CGFloat] = [:]
        for window in NSApp.windows {
            guard let contentView = window.contentView else {
                continue
            }

            for splitView in Self.splitViews(in: contentView) {
                guard let controller = splitView.delegate as? NSSplitViewController else {
                    continue
                }

                // Timer passes touch only trees whose sidebar width has
                // stopped moving: newly attached trees (inactive-tab splits)
                // first report a pre-layout width, and writing item
                // properties in that window races the bridge's own layout
                // and pins the column at the wrong width (measured round 9:
                // Config restored at 200 instead of 320). Notification
                // passes fire after a resize completes, so they are always
                // safe and refresh the observed width.
                let splitID = ObjectIdentifier(splitView)
                let currentWidth = splitView.arrangedSubviews.first?.frame.width ?? 0
                if settledOnly, observedWidths[splitID] != currentWidth {
                    seenWidths[splitID] = currentWidth
                    continue
                }
                seenWidths[splitID] = currentWidth

                for item in controller.splitViewItems where item.behavior == .sidebar {
                    // Write only when a value differs. The reassert timer
                    // calls this pass twice a second and notifications fire
                    // during divider drags; unconditional NSSplitViewItem
                    // property writes re-run AppKit layout on the main
                    // thread at every tick (owner remark, round 7), so a
                    // steady-state pass must be read-only.
                    if item.isCollapsed {
                        item.isCollapsed = false
                    }
                    if item.canCollapse {
                        item.canCollapse = false
                    }
                    if item.minimumThickness != AppModel.sidebarMinColumnWidth {
                        item.minimumThickness = AppModel.sidebarMinColumnWidth
                    }
                    if item.maximumThickness != AppModel.sidebarMaxColumnWidth {
                        item.maximumThickness = AppModel.sidebarMaxColumnWidth
                    }
                }
                // Keep a cursor-only overlay pinned to the divider (see
                // DividerCursorView); its frame follows every divider move.
                // The bridge reports dividerThickness as 1 and the divider
                // line itself is half a point (measured via the AX splitter),
                // so the band is centered on the sidebar column edge with
                // the standard ~10pt AppKit divider hit width.
                let sidebarMaxX = splitView.arrangedSubviews.first?.frame.maxX ?? 0
                let dividerFrame = CGRect(
                    x: sidebarMaxX - 5,
                    y: 0,
                    width: 10,
                    height: splitView.bounds.height
                )
                // The split trees of inactive tabs attach offscreen and
                // later re-attach without firing any notification this guard
                // observes (hunt finding, round 9), so per pass compare an
                // attachment signature and force-register the native
                // divider's cursor rect when it changes — the window's
                // AppKit cursor rects are otherwise click-armed only.
                let id = ObjectIdentifier(splitView)
                let signature = "\(splitView.window != nil)-\(splitView.subviews.count)"
                let signatureChanged = attachmentSignatures[id] != signature
                var createdOverlay = false
                if let overlay = splitView.subviews.compactMap({ $0 as? DividerCursorView }).first {
                    if overlay.frame != dividerFrame {
                        overlay.frame = dividerFrame
                    }
                } else {
                    splitView.addSubview(DividerCursorView(frame: dividerFrame))
                    createdOverlay = true
                }
                if signatureChanged || createdOverlay {
                    for subview in splitView.subviews {
                        splitView.window?.invalidateCursorRects(for: subview)
                    }
                }
                seenSignatures[id] = signature
            }
        }

        // Drop entries whose split tree went away; keep the rest.
        attachmentSignatures = seenSignatures
        observedWidths = seenWidths
    }

    private static func splitViews(in view: NSView) -> [NSSplitView] {
        var out: [NSSplitView] = []
        if let split = view as? NSSplitView {
            out.append(split)
        }

        for subview in view.subviews {
            out.append(contentsOf: splitViews(in: subview))
        }

        return out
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
                switch model.selectedTab {
                case .keys:
                    model.activeKeySheet = .generateKey
                case .config:
                    guard !model.isReadOnlyModeEnabled else {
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
