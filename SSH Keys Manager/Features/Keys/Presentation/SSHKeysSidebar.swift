import SwiftUI

struct SSHKeysSidebar: View {
    let keys: [SSHKeyItem]
    let sshDirectoryPath: String
    let isLoading: Bool
    let errorMessage: String?
    let canRevealSSHDirectory: Bool
    let onRevealDirectory: () -> Void
    /// Rendered in place of the list when nothing is displayed (HIG M2).
    let emptyStateContent: AppEmptyStateContent
    @Binding var searchText: String
    let rowActions: SSHKeyRowActions
    @Binding var selectedKeyID: SSHKeyItem.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ONE header row (owner decision, PR #17 remark 1): count-title
            // leading, spacer, path trailing — the count keeps its
            // subheadline-semibold type, the path keeps its caption
            // secondary style, 28pt hit, help, and middle truncation.
            HStack(alignment: .center, spacing: 8) {
                Text(keyCountTitle)
                    .font(.subheadline.weight(.semibold))

                Spacer(minLength: 8)

                RevealPathButton(
                    path: SSHWorkspacePath.displayPath(for: sshDirectoryPath),
                    canRevealPath: canRevealSSHDirectory,
                    helpText: "Reveal SSH directory in Finder",
                    action: onRevealDirectory
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Search at the TOP of the sidebar (HIG M1,
            // search-fields.md: "Include search at the top of the sidebar
            // when filtering content or navigation there") — directly under
            // the header block, filtering the list below it live.
            SidebarSearchField(text: $searchText, placeholder: "Filter keys")
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            SSHKeyList(
                keys: keys,
                isLoading: isLoading,
                errorMessage: errorMessage,
                emptyStateContent: emptyStateContent,
                rowActions: rowActions,
                selectedKeyID: $selectedKeyID
            )
        }
    }

    private var keyCountTitle: String {
        let count = keys.count
        let noun = count == 1 ? "key" : "keys"
        return "\(count) \(noun)"
    }
}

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
                title: "No SSH Keys Yet",
                message: "Generate a key pair to get started.",
                systemImage: "key",
                primaryAction: AppEmptyStateAction(
                    title: "Generate New Key",
                    systemImage: "plus",
                    action: onGenerateKey
                )
            )
        }

        return AppEmptyStateContent(
            title: "No Matching Keys",
            message: "No keys match the current search or filter.",
            systemImage: "line.3.horizontal.decrease.circle"
        )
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
            Toggle("All (\(completePairCount + otherKeyCount))", isOn: listBinding(.all))
            Toggle("Complete Pairs (\(completePairCount))", isOn: listBinding(.completePairs))
            Toggle("Other Files (\(otherKeyCount))", isOn: listBinding(.otherKeys))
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
