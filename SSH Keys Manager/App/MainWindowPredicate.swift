import AppKit
import SwiftUI

/// Identifies the single-window app's main window. Its title follows the
/// active tab ("SSH Keys" / "SSH Config"), so it is identified by
/// exclusion: a controllable standard window that is not the settings
/// window. Shared by the app delegate (window configuration, traffic
/// light interception) and the presence coordinator (status-menu
/// visibility) so both answer the question the same way.
enum MainWindowPredicate {
    nonisolated static func isMainWindow(_ window: NSWindow) -> Bool {
        MainActor.assumeIsolated {
            !isSettingsWindow(window) && canControlTrafficLights(window)
        }
    }

    static func isSettingsWindow(_ window: NSWindow) -> Bool {
        window.identifier?.rawValue == SettingsView.windowID
    }

    private static func canControlTrafficLights(_ window: NSWindow) -> Bool {
        window.styleMask.contains(.miniaturizable) && !(window is NSPanel)
    }
}
