import SwiftUI

/// Reports the sidebar column's width changes to the shared model width.
///
/// A background `GeometryReader`, not `onGeometryChange` on the sidebar
/// content: the latter stops divider dragging (measured on this bridge).
/// No initial write — when this tab's split tree re-attaches it lays out
/// at its stale width first, and writing that into the shared model would
/// erase the other tab's width (PR #17 remark 5). The SidebarCollapseGuard
/// syncs the tree to the shared width instead; every later width change
/// (drag or heal) flows through onChange.
struct SidebarWidthReporter: ViewModifier {
    @Binding var width: CGFloat

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { geo in
                Color.clear
                    .onChange(of: geo.size.width) { _, newValue in
                        width = newValue
                    }
            }
        )
    }
}
