import SwiftUI

struct SSHKeyMetadataCard: View {
    private let labelWidth: CGFloat = 110

    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        InfoCard(spacing: 6, padding: 16) {
            DetailField(
                title: "Type",
                value: key.type,
                isMonospaced: true,
                labelWidth: labelWidth
            )
            DetailField(
                title: "Passphrase",
                value: key.isPassphraseProtected ? "yes" : "no",
                isMonospaced: true,
                labelWidth: labelWidth
            )
            DetailField(
                title: "Fingerprint",
                value: key.fingerprint,
                isMonospaced: true,
                truncatesValue: true,
                valueTruncationMode: .middle,
                isValueSelectable: false,
                labelWidth: labelWidth
            )
            .contentShape(Rectangle())
            .contextMenu {
                Button("Copy Fingerprint") { actions.copyFingerprint(key) }
            }
            keyPath("Private Key Path", path: key.privateKeyPath, copyTitle: "Copy Private Key Path")
            keyPath("Public Key Path", path: key.publicKeyPath, copyTitle: "Copy Public Key Path")
            DetailField(
                title: "Created",
                value: key.createdAt.formatted(date: .abbreviated, time: .omitted),
                isMonospaced: true,
                labelWidth: labelWidth
            )
        }
    }

    private func keyPath(_ title: String, path: String?, copyTitle: LocalizedStringKey) -> some View {
        DetailField(
            title: title,
            value: path ?? "Unavailable",
            isMonospaced: true,
            truncatesValue: true,
            valueTruncationMode: .middle,
            isValueSelectable: false,
            labelWidth: labelWidth
        )
        .contentShape(Rectangle())
        .help(path ?? "Unavailable")
        .contextMenu {
            if let path {
                Button(copyTitle) { actions.copyPath(path) }
            }
        }
    }
}
