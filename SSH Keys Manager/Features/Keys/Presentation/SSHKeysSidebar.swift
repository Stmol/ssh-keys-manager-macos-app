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
            SidebarListInitialFocus(
                searchText: $searchText,
                placeholder: "Filter keys",
                listIsVisible: !isLoading && errorMessage == nil && !keys.isEmpty
            ) { listFocus in
                SSHKeyList(
                    keys: keys,
                    listFocus: listFocus,
                    isLoading: isLoading,
                    errorMessage: errorMessage,
                    emptyStateContent: emptyStateContent,
                    rowActions: rowActions,
                    selectedKeyID: $selectedKeyID
                )
            }
        }
    }

    private var keyCountTitle: String {
        let count = keys.count
        let noun = count == 1 ? "key" : "keys"
        return "\(count) \(noun)"
    }
}
