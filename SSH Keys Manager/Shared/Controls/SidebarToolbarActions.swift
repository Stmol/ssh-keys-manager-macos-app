import SwiftUI

/// Keep a single native toolbar item across tab and width changes. Only the
/// secondary actions move into the menu; the primary action stays on the right.
struct SidebarToolbarActions<Primary: View, Secondary: View>: View {
    @Binding var width: CGFloat
    let overflowHelp: String
    let primary: Primary
    @ViewBuilder let secondary: (_ isWide: Bool) -> Secondary

    var body: some View {
        HStack(spacing: 0) {
            if AppModel.isSidebarToolbarWide(width) {
                secondary(true)
                    .labelStyle(.iconOnly)
            } else {
                Menu {
                    secondary(false)
                } label: {
                    Label("More Actions", systemImage: "ellipsis")
                        .labelStyle(.iconOnly)
                }
                .menuIndicator(.hidden)
                .help(overflowHelp)
            }

            primary
                .labelStyle(.iconOnly)
        }
        .font(.body.weight(.medium))
    }
}
