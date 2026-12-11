import SwiftUI

struct SSHKeyDetailContent: View {
    private let contentSpacing: CGFloat = 14

    let key: SSHKeyItem
    let isReadOnlyModeEnabled: Bool
    let actions: SSHKeyDetailActions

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
                    onCopyFingerprint: actions.copyFingerprint
                )

                SSHKeyActionsView(
                    canCopyPublicKey: key.publicKeyPath != nil,
                    canCopyPrivateKey: key.privateKeyPath != nil,
                    canEditComment: key.publicKeyPath != nil,
                    isReadOnlyModeEnabled: isReadOnlyModeEnabled,
                    hasPrivateKey: key.privateKeyPath != nil,
                    isPassphraseProtected: key.isPassphraseProtected,
                    onReveal: actions.reveal,
                    onCopyPublicKey: {
                        Task {
                            await actions.copyPublicKey()
                        }
                    },
                    onCopyPrivateKey: {
                        Task {
                            await actions.copyPrivateKey()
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
        actions.presentSheet(.rename(key))
    }

    private func showDuplicateSheet() {
        actions.presentSheet(.duplicate(key))
    }

    private func showEditCommentSheet() {
        actions.presentSheet(.editComment(key))
    }

    private func showChangePassphraseSheet() {
        actions.presentSheet(key.isPassphraseProtected ? .changePassphrase(key) : .addPassphrase(key))
    }

    private func confirmDelete() {
        actions.presentSheet(.delete(key))
    }
}
