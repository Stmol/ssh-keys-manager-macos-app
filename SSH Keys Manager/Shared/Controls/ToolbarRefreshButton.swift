import SwiftUI

/// Toolbar refresh action — the wide cluster's leading button. One symbol
/// weight (medium) across every toolbar action (round 4).
struct ToolbarRefreshButton: View {
    let title: String
    let help: String
    var isDisabled: Bool
    let action: () -> Void

    init(
        title: String,
        help: String,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.help = help
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        Button(title, systemImage: "arrow.clockwise", action: action)
            .font(.body.weight(.medium))
            .disabled(isDisabled)
            .help(help)
    }
}
