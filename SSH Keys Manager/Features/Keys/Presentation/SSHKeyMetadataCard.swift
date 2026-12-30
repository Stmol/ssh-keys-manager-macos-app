import SwiftUI

struct SSHKeyMetadataCard: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        let locale = L10n.shared.language == nil ? Locale.autoupdatingCurrent : L10n.locale
        InfoCard(spacing: 0, padding: 16) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                field(L10n.text("Type"), key.displayType)
                field(L10n.text("Passphrase Status"), key.passphraseStatus)
                field(L10n.text("Fingerprint"), key.fingerprint)
                field(L10n.text("Private Key Path"), key.privateKeyPath)
                field(L10n.text("Public Key Path"), key.publicKeyPath)
                field(L10n.text("Created"), key.createdAt.formatted(.dateTime.year().month().day().locale(locale)))
            }
        }
    }

    private func field(_ title: String, _ value: String?) -> some View {
        DetailField(title: title, value: value, onCopy: actions.copyValue)
    }
}
