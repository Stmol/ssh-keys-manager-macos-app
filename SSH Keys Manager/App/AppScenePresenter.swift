import AppKit
import SwiftUI

/// Bridges SwiftUI scene actions to the AppKit delegate layer. The
/// `openWindow` environment action exists only inside the scene graph, so
/// the Settings commands capture it here at launch; the delegate then
/// drives scenes from outside the graph — the launch pass presents the
/// main window when restoration did not, and the reopen path presents it
/// when no window exists. Measured live (phase 6 round 3): `openWindow`
/// works even while the window server's pending state restoration would
/// never deliver the window.
final class AppScenePresenter {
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
        openWindow?(id: SettingsView.windowID)
    }
}
