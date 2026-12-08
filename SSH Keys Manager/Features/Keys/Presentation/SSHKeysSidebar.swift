import SwiftUI

struct SSHKeysSidebar: View {
    let keys: [SSHKeyItem]
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let canRevealSSHDirectory: Bool
    let onRevealDirectory: () -> Void
    @Binding var searchText: String
    let rowActions: SSHKeyRowActions
    @Binding var selectedKeyID: SSHKeyItem.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(keyCountTitle)
                    .font(.subheadline.weight(.semibold))

                RevealPathButton(
                    path: SSHWorkspacePath.displayPath(for: sshDirectoryPath),
                    canRevealPath: canRevealSSHDirectory,
                    helpText: "Reveal SSH directory in Finder",
                    action: onRevealDirectory
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 6)

            SSHKeyList(
                keys: keys,
                isLoading: isLoading,
                errorMessage: errorMessage,
                rowActions: rowActions,
                selectedKeyID: $selectedKeyID
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SidebarSearchField(text: $searchText, placeholder: "Filter")
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 10)
            }
        }
    }

    private var keyCountTitle: String {
        let count = keys.count
        let noun = count == 1 ? "key" : "keys"
        return "\(count) \(noun)"
    }
}

/// Keys-area list filter as a native menu with checkmarked toggles.
struct SSHKeyFilterMenu: View {
    @Binding var selectedList: SSHKeyListKind
    let completePairCount: Int
    let otherKeyCount: Int
    /// `false` renders a text label for use as a submenu inside the
    /// narrow-column "..." pull-down (owner decision, round 6).
    var showsIconOnlyLabel = true

    var body: some View {
        Menu {
            Toggle("Pairs (\(completePairCount))", isOn: listBinding(.completePairs))
            Toggle("Other (\(otherKeyCount))", isOn: listBinding(.otherKeys))
        } label: {
            if showsIconOnlyLabel {
                Label("Filter SSH keys", systemImage: "line.3.horizontal.decrease.circle")
                    .labelStyle(.iconOnly)
            } else {
                Label("Filter SSH keys", systemImage: "line.3.horizontal.decrease.circle")
            }
        }
        .menuIndicator(showsIconOnlyLabel ? .hidden : .automatic)
        .help("Filter SSH keys")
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
