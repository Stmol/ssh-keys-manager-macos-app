import SwiftUI

/// Selects the keys sidebar's empty-state content (HIG M2), a pure function
/// of the workspace's key count so it is unit-testable: call when the
/// displayed list is empty. A workspace with no keys at all invites the
/// next action (Generate — creating files, so it stays available in
/// read-only mode); keys that exist but are filtered out get a filter
/// hint only.
enum SSHKeysSidebarEmptyState {
    static func content(
        totalKeyCount: Int,
        onGenerateKey: @escaping () -> Void
    ) -> AppEmptyStateContent {
        if totalKeyCount == 0 {
            return AppEmptyStateContent(
                title: L10n.text("No SSH Keys Yet"),
                message: L10n.text("Generate a key pair to get started."),
                systemImage: "key",
                primaryAction: AppEmptyStateAction(
                    title: L10n.text("Generate New Key"),
                    systemImage: "plus",
                    action: onGenerateKey
                )
            )
        }

        return AppEmptyStateContent(
            title: L10n.text("No Matching Keys"),
            message: L10n.text("No keys match the current search or filter."),
            systemImage: "line.3.horizontal.decrease.circle"
        )
    }
}
