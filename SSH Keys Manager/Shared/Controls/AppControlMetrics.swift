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

    /// The sidebar row icon cell: a 1:1 square the glyph centers in
    /// (owner revision, sidebar refresh follow-up round: the icon must
    /// read as sitting inside a square box).
    static let rowIconCellSize: CGFloat = 24
    /// Equalizes the icon cell's horizontal padding (same follow-up
    /// round): the cell's leading inset from the row edge is the sidebar
    /// List's own content inset (measured ~6.5pt on this OS), while the
    /// gap to the title column is the row HStack's 10pt spacing — this
    /// pad brings the leading side up to the same 10pt so the glyph
    /// reads centered in its square at every sidebar width. Pixel-gated:
    /// the inset/gap equality is re-measured in the eval drive.
    static let rowIconLeadingPadding: CGFloat = 3.5
    /// The gap between the icon cell and the title column — the row
    /// layout's other half of the symmetric pair.
    static let rowIconTitleSpacing: CGFloat = 10
}
