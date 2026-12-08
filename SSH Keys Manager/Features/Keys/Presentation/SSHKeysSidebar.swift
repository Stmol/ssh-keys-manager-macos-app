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
    let onGenerateKey: (SSHKeyGenerationRequest) async throws -> Void
    let availableKeyName: (String) async -> String?
    @Binding var selectedList: SSHKeyListKind
    @Binding var sortOrder: SSHKeySortOrder
    @Binding var selectedKeyID: SSHKeyItem.ID?
    @Binding var searchText: String
    @State private var activeSheet: SSHKeysSidebarSheet?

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
                    activeSheet = .generateKey
                }
            }
        )
        .sheet(item: $activeSheet, content: sheetContent)
    }

    @ViewBuilder
    private func sheetContent(_ sheet: SSHKeysSidebarSheet) -> some View {
        switch sheet {
        case .generateKey:
            GenerateSSHKeyView(
                sshDirectoryPath: sshDirectoryPath,
                availableKeyName: availableKeyName,
                onGenerate: onGenerateKey
            )
        }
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

private enum SSHKeysSidebarSheet: String, Identifiable {
    case generateKey

    var id: String {
        rawValue
    }
}
