import SwiftUI

/// Row-level actions presented by the keys list's context menu. Built by the
/// area view on top of the shared model; the list and rows stay model-free.
struct SSHKeyRowActions {
    /// False while the app runs in read-only mode: mutations of existing
    /// files (rename, delete) disable in every entry point.
    let canMutateExistingFiles: Bool
    let copyPublicKey: (SSHKeyItem) -> Void
    let copyPrivateKey: (SSHKeyItem) -> Void
    let copyFingerprint: (SSHKeyItem) -> Void
    let rename: (SSHKeyItem) -> Void
    let duplicate: (SSHKeyItem) -> Void
    let reveal: (SSHKeyItem) -> Void
    let delete: (SSHKeyItem) -> Void
}

struct SSHKeyList: View {
    let keys: [SSHKeyItem]
    let isLoading: Bool
    let errorMessage: String?
    /// Rendered in place of the list when nothing is displayed (HIG M2):
    /// the area view selects between the no-keys call to action and the
    /// filtered-empty hint.
    let emptyStateContent: AppEmptyStateContent
    let rowActions: SSHKeyRowActions
    @Binding var selectedKeyID: SSHKeyItem.ID?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading SSH keys...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                AppEmptyStateView(
                    content: AppEmptyStateContent(
                        title: "Unable to Load SSH Keys",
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
                        SSHKeyRow(key: key)
                            .tag(key.id)
                            .contextMenu {
                                contextMenu(for: key)
                            }
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Mirrors the detail view's actions: every item exists there or in the
    /// menu bar. Mutations of existing files (Rename…, Delete…) disable in
    /// read-only mode; copying, duplicating, and revealing stay available.
    @ViewBuilder
    private func contextMenu(for key: SSHKeyItem) -> some View {
        Button("Copy Public Key") {
            rowActions.copyPublicKey(key)
        }
        .disabled(key.publicKeyPath == nil)

        Button("Copy Private Key") {
            rowActions.copyPrivateKey(key)
        }
        .disabled(key.privateKeyPath == nil)

        Button("Copy Fingerprint") {
            rowActions.copyFingerprint(key)
        }

        Divider()

        Button("Rename…") {
            rowActions.rename(key)
        }
        .disabled(!rowActions.canMutateExistingFiles)

        Button("Duplicate…") {
            rowActions.duplicate(key)
        }

        Button("Reveal in Finder") {
            rowActions.reveal(key)
        }

        Divider()

        Button("Delete…", role: .destructive) {
            rowActions.delete(key)
        }
        .disabled(!rowActions.canMutateExistingFiles)
    }
}
