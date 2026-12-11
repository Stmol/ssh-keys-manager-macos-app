import SwiftUI

struct SSHKeyDetailContent: View {
    private let contentSpacing: CGFloat = 14

    let key: SSHKeyItem
    let isReadOnlyModeEnabled: Bool
    let onReveal: () -> Void
    let onCopyPublicKey: () async -> Void
    let onCopyPrivateKey: () async -> Void
    let onCopyFingerprint: () -> Void
    let onRename: (String) async throws -> Void
    let onDuplicate: (String) async throws -> Void
    let onUpdateComment: (String) async throws -> Void
    let onChangePassphrase: (String, String) async throws -> Void
    let onDelete: () async throws -> Void
    let onPresentSheet: (SSHKeyDetailSheet) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: contentSpacing) {
                InfoCard {
                    DetailTitle(
                        title: key.name,
                        subtitle: key.comment,
                        systemImage: "key.viewfinder"
                    )
                }

                SSHKeyMetadataCard(
                    key: key,
                    onCopyFingerprint: onCopyFingerprint
                )

                SSHKeyActionsView(
                    canCopyPublicKey: key.publicKeyPath != nil,
                    canCopyPrivateKey: key.privateKeyPath != nil,
                    canEditComment: key.publicKeyPath != nil,
                    isReadOnlyModeEnabled: isReadOnlyModeEnabled,
                    hasPrivateKey: key.privateKeyPath != nil,
                    isPassphraseProtected: key.isPassphraseProtected,
                    onReveal: onReveal,
                    onCopyPublicKey: {
                        Task {
                            await onCopyPublicKey()
                        }
                    },
                    onCopyPrivateKey: {
                        Task {
                            await onCopyPrivateKey()
                        }
                    },
                    onRename: showRenameSheet,
                    onDuplicate: showDuplicateSheet,
                    onEditComment: showEditCommentSheet,
                    onChangePassphrase: showChangePassphraseSheet,
                    onDeleteRequest: confirmDelete
                )
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // Sheet cases capture the rendered key (owner round 8 F1): the action
    // buttons act on the key the user is looking at, so a mid-sheet filter
    // change cannot retarget the sheet's operation.
    private func showRenameSheet() {
        onPresentSheet(.rename(key))
    }

    private func showDuplicateSheet() {
        onPresentSheet(.duplicate(key))
    }

    private func showEditCommentSheet() {
        onPresentSheet(.editComment(key))
    }

    private func showChangePassphraseSheet() {
        onPresentSheet(key.isPassphraseProtected ? .changePassphrase(key) : .addPassphrase(key))
    }

    private func confirmDelete() {
        onPresentSheet(.delete(key))
    }
}
