import SwiftUI

struct SSHConfigSidebar: View {
    let entries: [SSHConfigEntry]
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let isConfigFileMissing: Bool
    let canRevealSSHDirectory: Bool
    let onRevealConfig: () -> Void
    let onRefresh: () -> Void
    let onCheckHostReachability: () -> Void
    let onAddHost: () -> Void
    let isCheckingHosts: Bool
    let hostStatuses: [SSHConfigEntry.ID: SSHConfigHostReachabilityStatus]
    @Binding var sortOrder: SSHConfigSortOrder
    @Binding var selectedEntryID: SSHConfigEntry.ID?
    @Binding var configSearchText: String

    var body: some View {
        AppSidebarPanel(
            title: hostCountTitle,
            path: configPath,
            canRevealPath: canRevealSSHDirectory,
            revealHelp: "Reveal SSH config in Finder",
            onRevealPath: onRevealConfig,
            trailingActions: {
                SidebarRefreshButton(
                    isLoading: isLoading,
                    helpText: "Refresh SSH config from disk",
                    accessibilityLabel: "Refresh SSH config",
                    action: onRefresh
                )
                SidebarHostCheckButton(
                    isChecking: isCheckingHosts,
                    action: onCheckHostReachability
                )
                SortOrderMenu(
                    sortOrder: $sortOrder,
                    help: "Sort SSH config hosts",
                    accessibilityLabel: "Sort SSH config hosts"
                )
            },
            content: {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Search hosts...", text: $configSearchText)
                        .textFieldStyle(.roundedBorder)

                    SSHConfigEntryList(
                        entries: entries,
                        isLoading: isLoading,
                        errorMessage: errorMessage,
                        isConfigFileMissing: isConfigFileMissing,
                        hostStatuses: hostStatuses,
                        selectedEntryID: $selectedEntryID,
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            },
            footer: {
                SidebarPrimaryActionButton(
                    title: "Add Host Entry",
                    systemImage: "plus.circle.fill",
                    helpText: "Append a Host block to SSH config",
                    isDisabled: isConfigFileMissing,
                    action: onAddHost
                )
            }
        )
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

private struct SidebarHostCheckButton: View {
    let isChecking: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Check SSH host reachability", systemImage: "dot.radiowaves.left.and.right")
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .frame(width: AppControlMetrics.iconButtonSize, height: AppControlMetrics.iconButtonSize)
        .disabled(isChecking)
        .help(isChecking ? "Checking SSH host reachability" : "Check SSH host reachability")
    }
}
