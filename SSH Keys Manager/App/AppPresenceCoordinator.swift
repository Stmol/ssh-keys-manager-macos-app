import AppKit

/// Owns the app's activation policy and menu bar extra together.
@MainActor
final class AppPresenceCoordinator {
    private var statusMenuController: StatusMenuController?
    private weak var model: AppModel?
    private let showAppWindow: () -> Void
    private weak var windowBeforeDockRemoval: NSWindow?
    private var dockRemovalTime: TimeInterval = 0

    init(model: AppModel, showAppWindow: @escaping () -> Void) {
        self.model = model
        self.showAppWindow = showAppWindow
    }

    static func applyActivationPolicy(for mode: AppPresenceMode, preserveActivation: Bool) -> Bool {
        let desiredPolicy: NSApplication.ActivationPolicy = mode.showsDockIcon ? .regular : .accessory
        guard NSApp.activationPolicy() != desiredPolicy else {
            return true
        }

        let wasActive = NSApp.isActive
        guard NSApp.setActivationPolicy(desiredPolicy) else {
            return false
        }

        // Request reactivation immediately. Window ordering is handled
        // separately once AppKit has processed the policy change.
        if preserveActivation && wasActive {
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    func applyMode() {
        guard let model else {
            return
        }

        let mode = model.appPresenceMode
        let hadStatusItem = statusMenuController != nil
        let removingDock = mode == .menuBarOnly && NSApp.activationPolicy() == .regular
        cancelFocusRecovery()
        if removingDock, NSApp.isActive, let window = NSApp.keyWindow,
           window.canBecomeKey, window.isOnActiveSpace {
            windowBeforeDockRemoval = window
            dockRemovalTime = ProcessInfo.processInfo.systemUptime
        }
        // Keep a way to reopen the app throughout the policy switch.
        // Creating the status item during reactivation can disrupt focus.
        if mode.showsMenuBarExtra {
            syncStatusItem(with: mode)
        }

        guard Self.applyActivationPolicy(for: mode, preserveActivation: true) else {
            cancelFocusRecovery()
            // Reflect the actual policy in Settings and keep a way to
            // reopen the app even if the first switch at launch failed.
            let fallback: AppPresenceMode
            if NSApp.activationPolicy() == .regular {
                fallback = hadStatusItem ? .dockAndMenuBar : .dockOnly
            } else {
                fallback = .menuBarOnly
            }
            syncStatusItem(with: fallback)
            model.appPresenceMode = fallback
            model.showNotification("Couldn’t change the app icon setting.", kind: .warning)
            return
        }

        if windowBeforeDockRemoval != nil {
            scheduleWindowOrdering()

            // WindowServer can still reorder windows after didBecomeActive.
            // Once the Dock transition settles, only adjust stacking. Never
            // request activation or change the key window from this callback.
            let started = dockRemovalTime
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(450)) { [weak self] in
                guard let self, self.dockRemovalTime == started else { return }
                self.restoreWindowOrder(allowActivation: false)
                self.cancelFocusRecovery()
            }
        }

        if !mode.showsMenuBarExtra {
            syncStatusItem(with: mode)
        }
    }

    func cancelFocusRecovery() {
        windowBeforeDockRemoval = nil
    }

    // Resignation can arrive during setActivationPolicy or later, while
    // NSWorkspace still reports this app as frontmost. Let AppKit finish
    // the notification before checking activation and ordering windows.
    func scheduleWindowOrdering() {
        guard windowBeforeDockRemoval != nil else { return }
        let started = dockRemovalTime
        DispatchQueue.main.async { [weak self] in
            guard let self, self.dockRemovalTime == started else { return }
            self.restoreWindowOrder(allowActivation: true)
        }
    }

    private func restoreWindowOrder(allowActivation: Bool) {
        guard let window = windowBeforeDockRemoval else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - dockRemovalTime
        guard elapsed < 0.75, !NSApp.isHidden, window.isVisible, window.isOnActiveSpace,
              !window.isMiniaturized,
              NSApp.activationPolicy() == .accessory else {
            cancelFocusRecovery()
            return
        }
        let input: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel]
        guard input.allSatisfy({
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) > elapsed
        }) else {
            cancelFocusRecovery()
            return
        }
        // AppKit may report resignation late in the Dock transition.
        // Only event-driven passes can restore focus, never the final timer.
        if allowActivation {
            if !NSApp.isActive {
                NSApp.activate(ignoringOtherApps: true)
                return
            }
            if !window.isKeyWindow {
                window.makeKeyAndOrderFront(nil)
            }
        }

        // Activation alone can leave the main window behind another app.
        // Never reopen a closed, hidden or minimized window.
        guard NSApp.isActive, window.isKeyWindow else { return }
        for other in NSApp.windows where other !== window && MainWindowPredicate.isMainWindow(other)
            && other.isVisible && !other.isMiniaturized && other.isOnActiveSpace {
            other.order(.below, relativeTo: window.windowNumber)
        }
    }

    private func syncStatusItem(with mode: AppPresenceMode) {
        if mode.showsMenuBarExtra {
            if statusMenuController == nil, let model {
                statusMenuController = StatusMenuController(
                    model: model,
                    showApp: { [weak self] in self?.showAppWindow() },
                    hideApp: { [weak self] in self?.hideMainWindow() },
                    isMainWindowVisible: { [weak self] in self?.isMainWindowVisible() ?? false }
                )
            }
        } else if let statusMenuController {
            statusMenuController.removeFromStatusBar()
            self.statusMenuController = nil
        }
    }

    private func hideMainWindow() {
        for window in NSApp.windows where MainWindowPredicate.isMainWindow(window) {
            window.orderOut(nil)
        }
    }

    private func isMainWindowVisible() -> Bool {
        NSApp.windows.contains { window in
            MainWindowPredicate.isMainWindow(window) && window.isOnActiveSpace
                && window.isVisible && !window.isMiniaturized
        }
    }
}

extension Notification.Name {
    static let appPresenceModeDidChange = Notification.Name("AppPresenceModeDidChange")
}
