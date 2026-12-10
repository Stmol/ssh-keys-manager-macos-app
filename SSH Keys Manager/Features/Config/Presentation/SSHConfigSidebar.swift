import SwiftUI

struct SSHConfigSidebar: View {
    let entries: [SSHConfigEntry]
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let canRevealSSHDirectory: Bool
    let onRevealConfig: () -> Void
    let hostStatuses: [SSHConfigEntry.ID: SSHConfigHostReachabilityStatus]
    /// Rendered in place of the list when nothing is displayed (HIG M2).
    let emptyStateContent: AppEmptyStateContent
    @Binding var searchText: String
    let rowActions: SSHConfigRowActions
    @Binding var selectedEntryID: SSHConfigEntry.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ONE header row (owner decision, PR #17 remark 1), matching the
            // keys sidebar: count leading, spacer, path trailing.
            HStack(alignment: .center, spacing: 8) {
                Text(hostCountTitle)
                    .font(.subheadline.weight(.semibold))

                Spacer(minLength: 8)

                RevealPathButton(
                    path: configPath,
                    canRevealPath: canRevealSSHDirectory,
                    helpText: "Reveal SSH config in Finder",
                    action: onRevealConfig
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Search at the TOP of the sidebar (HIG M1), matching the keys
            // sidebar, filtering the list below it live.
            SidebarSearchField(text: $searchText, placeholder: "Filter hosts")
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            SSHConfigEntryList(
                entries: entries,
                isLoading: isLoading,
                errorMessage: errorMessage,
                emptyStateContent: emptyStateContent,
                hostStatuses: hostStatuses,
                rowActions: rowActions,
                selectedEntryID: $selectedEntryID
            )
        }
    }

    private var configPath: String {
        SSHWorkspacePath.configDisplayPath(for: sshDirectoryPath)
    }

    private var hostCountTitle: String {
        let count = entries.count
        let noun = count == 1 ? "host" : "hosts"
        return "\(count) \(noun)"
    }
}

/// Selects the config sidebar's empty-state content (HIG M2), a pure
/// function of the config's host count so it is unit-testable: call when
/// the displayed list is empty. A config with no hosts invites the next
/// action; hosts that exist but are filtered out get a filter hint only.
/// The Add Host call to action disables — never hides — in read-only mode
/// (adding writes to the existing config file), like every other entry
/// point.
enum SSHConfigSidebarEmptyState {
    static func content(
        totalHostCount: Int,
        canAddHost: Bool,
        onAddHost: @escaping () -> Void
    ) -> AppEmptyStateContent {
        if totalHostCount == 0 {
            return AppEmptyStateContent(
                title: "No Hosts Yet",
                message: "Add a host entry to get started.",
                systemImage: "server.rack",
                primaryAction: AppEmptyStateAction(
                    title: "Add Host Entry…",
                    systemImage: "plus",
                    isEnabled: canAddHost,
                    action: onAddHost
                )
            )
        }

        return AppEmptyStateContent(
            title: "No Matching Hosts",
            message: "No hosts match the current search.",
            systemImage: "line.3.horizontal.decrease.circle"
        )
    }
}
