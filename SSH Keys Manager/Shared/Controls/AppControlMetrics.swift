import SwiftUI

enum AppControlMetrics {
    static let iconButtonSize: CGFloat = 28
    /// Desktop hit-target default (`02-design-system.md` §3): the minimum
    /// frame every standalone icon control's hit area must meet (HIG L3
    /// raised the form icon buttons from the former 20pt hard minimum).
    static let controlMinHit: CGFloat = 28
}
