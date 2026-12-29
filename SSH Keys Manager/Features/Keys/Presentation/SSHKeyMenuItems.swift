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
        .help(editHelp("Rename key files and update matching SSH config references."))

        if key.publicKeyPath != nil {
            Button("Edit Comment…", systemImage: "text.cursor") {
                actions.presentSheet(.editComment(key))
            }
            .disabled(!actions.canMutateExistingFiles)
            .help(editHelp("Edit the public key comment."))
        }

        if key.privateKeyPath != nil {
            Button(key.isPassphraseProtected ? "Change Passphrase…" : "Add Passphrase…", systemImage: "key.horizontal") {
                actions.editPassphrase(key)
            }
            .disabled(!actions.canMutateExistingFiles)
            .help(editHelp(key.isPassphraseProtected ? "Change the private key passphrase." : "Add a passphrase to the private key."))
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
        .help(editHelp("Delete this key's files."))
    }

    private func editHelp(_ description: String) -> String {
        actions.canMutateExistingFiles ? description : "Unavailable in read-only mode"
    }
}
