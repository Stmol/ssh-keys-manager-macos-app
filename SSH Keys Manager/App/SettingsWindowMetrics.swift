import AppKit
import SwiftUI

enum SettingsWindowMetrics {
    static let minWidth: CGFloat = 480
    static let maxWidth: CGFloat = 720
    static let minHeight: CGFloat = 320
    /// Portion of the form content height used for a fresh window's height.
    static let initialHeightFraction: CGFloat = 2.0 / 3.0
    /// NSWindow frame autosave name persisting the window frame across launches.
    static let frameAutosaveName = "SettingsWindow"
}
