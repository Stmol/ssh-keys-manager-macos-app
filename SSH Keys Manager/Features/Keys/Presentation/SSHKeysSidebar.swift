import SwiftUI

struct SSHKeysSidebar: View {
    let keys: [SSHKeyItem]
    let completePairCount: Int
    let otherKeyCount: Int
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let canRevealSSHDirectory: Bool
    let onRevealDirectory: () -> Void
    let onRefresh: () -> Void
    let onGenerateKeyRequest: () -> Void
    @Binding var selectedList: SSHKeyListKind
    @Binding var sortOrder: SSHKeySortOrder
    @Binding var selectedKeyID: SSHKeyItem.ID?
    @Binding var searchText: String

    var body: some View {
        AppSidebarPanel(
            title: keyCountTitle,
            path: SSHWorkspacePath.displayPath(for: sshDirectoryPath),
            canRevealPath: canRevealSSHDirectory,
            revealHelp: "Reveal SSH directory in Finder",
            onRevealPath: onRevealDirectory,
            trailingActions: {
                SidebarRefreshButton(
                    isLoading: isLoading,
                    helpText: "Refresh SSH keys from the selected directory",
                    accessibilityLabel: "Refresh SSH keys",
                    action: onRefresh
                )
                SSHKeyFilterMenu(
                    selectedList: $selectedList,
                    completePairCount: completePairCount,
                    otherKeyCount: otherKeyCount
                )
                SortOrderMenu(
                    sortOrder: $sortOrder,
                    help: "Sort SSH keys",
                    accessibilityLabel: "Sort SSH keys"
                )
            },
            content: {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Search keys...", text: $searchText)
                        .textFieldStyle(.roundedBorder)

                    SSHKeyList(
                        keys: keys,
                        isLoading: isLoading,
                        errorMessage: errorMessage,
                        selectedKeyID: $selectedKeyID
                    )
                }
            },
            footer: {
                SidebarPrimaryActionButton(
                    title: "Generate New Key",
                    systemImage: "plus.circle.fill",
                    helpText: "Generate a new private and public SSH key pair",
                    isDisabled: isLoading
                ) {
                    onGenerateKeyRequest()
                }
            }
        )
    }

    private var keyCountTitle: String {
        let count = keys.count
        let noun = count == 1 ? "key" : "keys"
        return "\(count) \(noun)"
    }
}

private struct SSHKeyFilterMenu: View {
    @Binding var selectedList: SSHKeyListKind
    let completePairCount: Int
    let otherKeyCount: Int

    var body: some View {
        Menu {
            Toggle("Pairs (\(completePairCount))", isOn: listBinding(.completePairs))
            Toggle("Other (\(otherKeyCount))", isOn: listBinding(.otherKeys))
        } label: {
            ToolbarIcon(systemName: "line.3.horizontal.decrease.circle")
        }
        .buttonStyle(AppToolbarButtonStyle())
        .menuIndicator(.hidden)
        .frame(width: 28, height: 28)
        .help("Filter SSH keys")
        .accessibilityLabel("Filter SSH keys")
    }

    private func listBinding(_ kind: SSHKeyListKind) -> Binding<Bool> {
        Binding(
            get: { selectedList == kind },
            set: { isSelected in
                if isSelected {
                    selectedList = kind
                }
            }
        )
    }
}
