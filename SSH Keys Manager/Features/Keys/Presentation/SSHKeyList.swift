import SwiftUI

struct SSHKeyList: View {
    let keys: [SSHKeyItem]
    let listFocus: FocusState<Bool>.Binding
    let isLoading: Bool
    let errorMessage: String?
    /// Rendered in place of the list when nothing is displayed (HIG M2):
    /// the area view selects between the no-keys call to action and the
    /// filtered-empty hint.
    let emptyStateContent: AppEmptyStateContent
    let rowActions: SSHKeyActions
    @Binding var selectedKeyID: SSHKeyItem.ID?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading SSH keys...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                AppEmptyStateView(
                    content: AppEmptyStateContent(
                        title: L10n.text("Unable to Load SSH Keys"),
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle"
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if keys.isEmpty {
                AppSidebarEmptyStateView(content: emptyStateContent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $selectedKeyID) {
                    ForEach(keys) { key in
                        SSHKeyRow(key: key, isSelected: key.id == selectedKeyID)
                            .tag(key.id)
                            .contextMenu {
                                contextMenu(for: key)
                            }
                    }
                }
                .listStyle(.sidebar)
                .focused(listFocus)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func contextMenu(for key: SSHKeyItem) -> some View {
        Button("Copy Public Key") {
            rowActions.copyPublicKey(key)
        }
        .disabled(key.publicKeyLine == nil)

        Button("Copy Private Key") {
            rowActions.copyPrivateKey(key)
        }
        .disabled(key.privateKeyPath == nil)

        Button("Copy Fingerprint") {
            rowActions.copyValue(key.fingerprint)
        }
        .disabled(key.fingerprint == nil)

        Divider()

        SSHKeyMenuItems(key: key, actions: rowActions)
    }
}
