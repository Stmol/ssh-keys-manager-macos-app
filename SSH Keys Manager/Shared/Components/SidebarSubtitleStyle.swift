import SwiftUI

/// The sidebar's secondary text style — ONE token shared by the row
/// subtitles (SSHKeyRow's key comment, SSHConfigRow's host name) and
/// the sidebar header's path label (owner revision, sidebar refresh
/// round: the path label must render with the exact subtitle font —
/// size, weight, and color — through the same token, not a lookalike),
/// so the header caption and the row captions cannot drift apart.
struct SidebarSubtitleStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

extension View {
    /// The shared sidebar secondary-line treatment: caption size at the
    /// secondary label color.
    func sidebarSubtitleStyle() -> some View {
        modifier(SidebarSubtitleStyle())
    }
}
