import SwiftUI

/// The toolbar targets the selected key. The sidebar targets the clicked row.
struct SSHKeyMenuItems: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        Button("Rename…", systemImage: "pencil") {
            actions.presentSheet(.rename(key))
        }
        .disabled(!actions.canMutateExistingFiles)
        .help(editHelp(L10n.text("Rename key files and update matching SSH config references.")))

        if key.publicKeyPath != nil {
            Button("Edit Comment…", systemImage: "text.cursor") {
                actions.presentSheet(.editComment(key))
            }
            .disabled(!actions.canMutateExistingFiles)
            .help(editHelp(L10n.text("Edit the public key comment.")))
        }

        if key.privateKeyPath != nil {
            Button(
                key.isPassphraseProtected ? L10n.text("Change Passphrase…") : L10n.text("Add Passphrase…"),
                systemImage: "key.horizontal"
            ) {
                actions.editPassphrase(key)
            }
            .disabled(!actions.canMutateExistingFiles)
            .help(editHelp(key.isPassphraseProtected
                ? L10n.text("Change the private key passphrase.")
                : L10n.text("Add a passphrase to the private key.")))
        }

        Divider()

        Button("Duplicate…", systemImage: "plus.square.on.square") {
            actions.presentSheet(.duplicate(key))
        }

        Button("Reveal in Finder", systemImage: "folder") {
            actions.reveal(key)
        }

        Divider()

        Button("Delete…", systemImage: "trash", role: .destructive) {
            actions.presentSheet(.delete(key))
        }
        .disabled(!actions.canMutateExistingFiles)
        .help(editHelp(L10n.text("Delete this key's files.")))
    }

    private func editHelp(_ description: String) -> String {
        actions.canMutateExistingFiles ? description : L10n.text("Unavailable in read-only mode")
    }
}
