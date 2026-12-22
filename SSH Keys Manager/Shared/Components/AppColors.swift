import AppKit
import SwiftUI

/// One source of truth for the app's custom color recipes (color parity,
/// the Settings and main windows render from the same definitions): every
/// recipe is DERIVED from a semantic system color — no fixed values, no
/// hard-coded RGB — so each token adapts to light, dark, and
/// increased-contrast contexts automatically (HIG color.md: "Avoid
/// hard-coding system color values", "Make sure all your app's colors work
/// well in light, dark, and increased contrast contexts").
///
/// One color means one thing: a recipe used for the same meaning in both
/// windows is the same token, so the two windows cannot drift apart again.
enum AppColors {
    /// Status chip fill: the status tint (green / orange) at the shared
    /// 14% strength. The read-only badge (main window) and the
    /// external-tool status badge (Settings) are the same kind of chip —
    /// a state indicator — so they share one recipe.
    static func statusTint(_ color: Color) -> Color {
        color.opacity(0.14)
    }

    /// Section card fill: quaternary at 30% — the one section gray shared
    /// by both windows. The Settings window's system grouped-form section
    /// cards already render this value (pixel-verified light mode
    /// rgb(247,247,247)); the main window's InfoCards use the same token so
    /// the two windows cannot drift apart again. Derived from the semantic
    /// hierarchy color, so it adapts to light, dark, and
    /// increased-contrast contexts like every other token here.
    /// A computed property rather than a `let`: the recipe composes the
    /// semantic hierarchical style with `.opacity`, whose result is an
    /// opaque `some ShapeStyle` a stored property cannot name.
    static var sectionFill: some ShapeStyle {
        HierarchicalShapeStyle.quaternary.opacity(0.3)
    }

    /// Identity chip fill: primary at 8% — the key type badge and the
    /// host user badge in the sidebar lists.
    static let chipFill = Color.primary.opacity(0.08)

    /// Hover affordance fill: the system quaternary label color — the
    /// light neutral pill that fades in behind the sidebar path label
    /// on hover (RevealPathButton), matching the first-party hover
    /// treatment for clickable inline labels. Derived from a semantic
    /// system color, so it adapts to light, dark, and
    /// increased-contrast contexts automatically.
    static let hoverFill = Color(nsColor: .quaternaryLabelColor)

    /// Warning card fill: orange at 10% — the external-tool warning card
    /// in Settings.
    static let warningFill = Color.orange.opacity(0.10)

    /// The reachability status dot palette (owner revision, PR #21
    /// follow-up): exact Apple system-color variants, owner-specified.
    /// Plain rows use the current appearance's system color (green
    /// #34C759 / red #FF3B30 in light mode); the selected row uses the
    /// paired variant (green #30D158 / red #FF453A) so the dot stands
    /// out against the light glass selection fill instead of sinking
    /// into it. Dark mode mirrors the same pairs: the system dark
    /// variants on plain rows, the brighter light variants on the
    /// selected row's dark fill. The values are Apple's own
    /// systemGreen/systemRed (and systemOrange) light + dark pair —
    /// intentionally exact rather than derived, per the owner's
    /// palette decision.
    static func statusDot(_ tint: StatusDotTint, isSelected: Bool) -> Color {
        switch (tint, isSelected) {
        case (.green, false):
            return dynamicStatusDot(light: 0x34C759, dark: 0x30D158)
        case (.green, true):
            return dynamicStatusDot(light: 0x30D158, dark: 0x34C759)
        case (.red, false):
            return dynamicStatusDot(light: 0xFF3B30, dark: 0xFF453A)
        case (.red, true):
            return dynamicStatusDot(light: 0xFF453A, dark: 0xFF3B30)
        case (.orange, false):
            return dynamicStatusDot(light: 0xFF9500, dark: 0xFF9F0A)
        case (.orange, true):
            return dynamicStatusDot(light: 0xFF9F0A, dark: 0xFF9500)
        }
    }

    /// The semantic status tints the reachability dot palette covers.
    enum StatusDotTint {
        case green
        case red
        case orange
    }

    /// An exact-value status dot color that flips with the appearance:
    /// `light` renders in light mode (and `dark` in dark mode).
    private static func dynamicStatusDot(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .vibrantDark]) != nil
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1
            )
        })
    }
}
