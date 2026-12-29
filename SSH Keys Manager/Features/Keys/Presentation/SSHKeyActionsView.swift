import SwiftUI

struct SSHKeyActionsView: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        InfoCard(spacing: 12, padding: 16) {
            HStack(spacing: 10) {
                AppButton("Copy Public Key", systemImage: "doc.on.doc", tone: .primary, expands: true) {
                    actions.copyPublicKey(key)
                }
                .disabled(key.publicKeyPath == nil)
                .help(key.publicKeyPath == nil ? "This key has no public key file." : "Copy public key to clipboard")

                AppButton("Copy Private Key", systemImage: "lock.doc", tone: .secondary, expands: true) {
                    actions.copyPrivateKey(key)
                }
                .disabled(key.privateKeyPath == nil)
                .help(key.privateKeyPath == nil ? "This key has no private key file." : "Copy private key to clipboard")
            }
        }
    }
}
