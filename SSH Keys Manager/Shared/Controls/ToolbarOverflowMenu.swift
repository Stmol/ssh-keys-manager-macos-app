import SwiftUI

/// The narrow-cluster "..." pull-down hosting the area's secondary actions
/// (owner decision, round 6): icon-only label, hidden menu indicator,
/// medium symbol weight (round 4).
struct ToolbarOverflowMenu<Content: View>: View {
    let help: String
    /// The built menu content, not an escaping builder closure.
    @ViewBuilder let content: Content

    init(help: String, @ViewBuilder content: () -> Content) {
        self.help = help
        self.content = content()
    }

    var body: some View {
        Menu {
            content
        } label: {
            Label("More Actions", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .font(.body.weight(.medium))
        .help(help)
    }
}
