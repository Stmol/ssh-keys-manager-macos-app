import SwiftUI

/// Corner radii for the app's section and box containers, so every window
/// rounds the same kind of surface the same way — one source of truth, no
/// per-surface forks. All users draw with the continuous corner style
/// (iOS-style squircle), matching `.rect(cornerRadius:style:)`.
enum AppSectionMetrics {
    /// Standalone padded section cards (InfoCard in the main window's
    /// detail panes and sheets).
    static let cardCornerRadius: CGFloat = 16

    /// Box containers nested inside or alongside sections: the Settings
    /// subfolder list, warning card, and monospaced path chips.
    static let boxCornerRadius: CGFloat = 10
}
