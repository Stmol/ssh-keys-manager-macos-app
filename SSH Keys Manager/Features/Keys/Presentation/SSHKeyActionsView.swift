import SwiftUI

struct SSHKeyActionsView: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        InfoCard(spacing: 6, padding: 16) {
            Text("Public Key")
                .font(.headline)
            keyField {
                if let line = key.publicKeyLine {
                    Text(verbatim: line)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Unavailable")
                        .foregroundStyle(.secondary)
                }
            }
            AppButton("Copy Public Key", systemImage: "doc.on.doc", tone: .primary) {
                actions.copyPublicKey(key)
            }
            .disabled(key.publicKeyLine == nil)
            .help(publicKeyHelp)

            Divider()
                .padding(.vertical, 4)

            Text("Private Key")
                .font(.headline)
            keyField {
                if key.privateKeyPath != nil {
                    // This constant reveals neither the key's contents nor its length.
                    Text(verbatim: "••••••••••••••••")
                        .lineLimit(1)
                        .accessibilityLabel("Hidden")
                } else {
                    Text("Unavailable")
                        .foregroundStyle(.secondary)
                }
            }
            AppButton("Copy Private Key", systemImage: "lock.doc") {
                actions.copyPrivateKey(key)
            }
            .disabled(key.privateKeyPath == nil)
            .help(key.privateKeyPath == nil ? "This key has no private key file." : "Copy private key to clipboard")
        }
    }

    private var publicKeyHelp: String {
        guard key.publicKeyPath != nil else {
            return "This key has no public key file."
        }
        return key.publicKeyLine == nil ? "Invalid public key format." : "Copy public key to clipboard"
    }

    private func keyField(@ViewBuilder content: () -> some View) -> some View {
        content()
            .font(.body.monospaced())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.background, in: .rect(cornerRadius: 6))
    }
}
