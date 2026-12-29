import SwiftUI

struct SSHKeyMetadataCard: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        InfoCard(spacing: 0, padding: 16) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                field("Type", key.type)
                field("Passphrase Status", key.passphraseStatus)
                field("Fingerprint", key.fingerprint)
                field("Private Key Path", key.privateKeyPath)
                field("Public Key Path", key.publicKeyPath)
                field("Created", key.createdAt.formatted(date: .abbreviated, time: .omitted))
            }
        }
    }

    private func field(_ title: String, _ value: String?) -> some View {
        DetailField(title: title, value: value, onCopy: actions.copyValue)
    }
}
