import AppKit
import SwiftUI

/// Size rules for the settings window: user-resizable, width capped, height
/// unlimited (edge to edge of the screen). A fresh window shows about two
/// thirds of the form content height; the window frame persists across
/// launches through NSWindow's frame autosave (set by the app delegate).
/// Startup geometry for the main window (phase 6 round 3): the Window scene
/// ignores `.defaultSize`, so the app delegate sizes the window explicitly on
/// a true first launch. 960x660 is the design's window minimum and default
/// (`02-design-system.md` section 9). Kept beside `SettingsWindowMetrics`
/// because both are managed by the same app-delegate window configuration.
enum MainWindowMetrics {
    static let defaultSize = CGSize(width: 960, height: 660)
    /// NSWindow frame autosave name persisting the window frame across
    /// launches (replaces macOS window restoration, which is disabled).
    static let frameAutosaveName = "MainWindow"
}
