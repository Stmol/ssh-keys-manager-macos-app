import SwiftUI

struct SSHConfigSidebar: View {
    let entries: [SSHConfigEntry]
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let canRevealSSHDirectory: Bool
    let isConfigFileMissing: Bool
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
                    helpText: isConfigFileMissing
                        ? L10n.text("Open SSH folder in Finder (config file missing)")
                        : L10n.text("Reveal SSH config in Finder"),
                    action: onRevealConfig
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Search at the TOP of the sidebar (HIG M1), matching the keys
            // sidebar, filtering the list below it live.
            SidebarListInitialFocus(
                searchText: $searchText,
                placeholder: L10n.text("Filter hosts"),
                listIsVisible: !isLoading && errorMessage == nil && !entries.isEmpty
            ) { listFocus in
                SSHConfigEntryList(
                    entries: entries,
                    listFocus: listFocus,
                    isLoading: isLoading,
                    errorMessage: errorMessage,
                    emptyStateContent: emptyStateContent,
                    hostStatuses: hostStatuses,
                    rowActions: rowActions,
                    selectedEntryID: $selectedEntryID
                )
            }
        }
    }

    private var configPath: String {
        SSHWorkspacePath.configDisplayPath(for: sshDirectoryPath)
    }

    private var hostCountTitle: String {
        let count = entries.count
        return L10n.text("\(count) hosts")
    }
}

/// Selects the config sidebar's empty-state content (HIG M2), a pure
/// function of the config's state so it is unit-testable: call when the
/// displayed list is empty. Three states (owner round 8 F3): a MISSING
/// config file points at the detail pane's Create Config action (no CTA
/// here — the Add Host write path needs the file to exist); a config with
/// no hosts invites the next action, with the Add Host call to action
/// disabling — never hiding — in read-only mode (adding writes to the
/// existing config file) like every other entry point; hosts that exist
/// but are filtered out get a filter hint only.
enum SSHConfigSidebarEmptyState {
    static func content(
        isConfigFileMissing: Bool,
        totalHostCount: Int,
        canAddHost: Bool,
        onAddHost: @escaping () -> Void
    ) -> AppEmptyStateContent {
        if isConfigFileMissing {
            return AppEmptyStateContent(
                title: L10n.text("Config File Missing"),
                message: L10n.text("No SSH config file was found in the selected directory. Use Create Config in the detail area to create it."),
                systemImage: "doc.badge.plus"
            )
        }

        if totalHostCount == 0 {
            return AppEmptyStateContent(
                title: L10n.text("No Hosts Yet"),
                message: L10n.text("Add a host entry to get started."),
                systemImage: "server.rack",
                primaryAction: AppEmptyStateAction(
                    title: L10n.text("Add Host Entry…"),
                    systemImage: "plus",
                    isEnabled: canAddHost,
                    action: onAddHost
                )
            )
        }

        return AppEmptyStateContent(
            title: L10n.text("No Matching Hosts"),
            message: L10n.text("No hosts match the current search."),
            systemImage: "line.3.horizontal.decrease.circle"
        )
    }
}
