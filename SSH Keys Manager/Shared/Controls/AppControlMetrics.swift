import SwiftUI

enum AppControlMetrics {
    static let iconButtonSize: CGFloat = 28
    /// Desktop hit-target default (`02-design-system.md` §3): the minimum
    /// frame every standalone icon control's hit area must meet (HIG L3
    /// raised the form icon buttons from the former 20pt hard minimum).
    static let controlMinHit: CGFloat = 28
    /// Capsule pill metrics — ONE geometry token for every capsule chip
    /// in the app (owner revision, sidebar refresh round: the sidebar
    /// header's hover pill must match the key type badge's capsule, not
    /// a lookalike): the identity chips (KeyTypeBadge, ConfigUserBadge)
    /// and the path label's hover pill share these paddings and the
    /// Capsule corner treatment, so their geometry cannot drift apart.
    static let pillHorizontalPadding: CGFloat = 8
    static let pillVerticalPadding: CGFloat = 4
}
