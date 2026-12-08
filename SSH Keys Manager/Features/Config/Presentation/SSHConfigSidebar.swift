import SwiftUI

struct SSHConfigSidebar: View {
    let entries: [SSHConfigEntry]
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let canRevealSSHDirectory: Bool
    let onRevealConfig: () -> Void
    let hostStatuses: [SSHConfigEntry.ID: SSHConfigHostReachabilityStatus]
    @Binding var searchText: String
    let rowActions: SSHConfigRowActions
    @Binding var selectedEntryID: SSHConfigEntry.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hostCountTitle)
                    .font(.subheadline.weight(.semibold))

                RevealPathButton(
                    path: configPath,
                    canRevealPath: canRevealSSHDirectory,
                    helpText: "Reveal SSH config in Finder",
                    action: onRevealConfig
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 6)

            SSHConfigEntryList(
                entries: entries,
                isLoading: isLoading,
                errorMessage: errorMessage,
                hostStatuses: hostStatuses,
                rowActions: rowActions,
                selectedEntryID: $selectedEntryID
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SidebarSearchField(text: $searchText, placeholder: "Search hosts")
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 10)
            }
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
