import SwiftUI

/// Report changes from the single sidebar shared by both detail tabs.
/// Skip the provisional initial width so the guard can restore the model
/// value on attachment. A background reader keeps the native divider
/// draggable on this bridge, unlike onGeometryChange on the content.
struct SidebarWidthReporter: ViewModifier {
    @Binding var width: CGFloat

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geo in
                Color.clear
                    .onChange(of: geo.size.width) { _, newValue in
                        width = newValue
                    }
            }
        }
    }
}
