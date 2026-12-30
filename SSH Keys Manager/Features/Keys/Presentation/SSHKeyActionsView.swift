import SwiftUI

struct SSHKeyActionsView: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var copyLabelWidth: CGFloat = 150
    @ScaledMetric(relativeTo: .body) private var copyLabelMinHeight: CGFloat = 20

    var body: some View {
        InfoCard(spacing: 12, padding: 16) {
            Text("Public Key")
                .font(.headline)
            publicKeyField
            copyButton("Copy Public Key", systemImage: "doc.on.doc") {
                actions.copyPublicKey(key)
            }
            .disabled(key.publicKeyLine == nil)
            .help(publicKeyHelp)
            .frame(maxWidth: .infinity, alignment: .trailing)

            Divider()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Private Key")
                        .font(.headline)
                    if key.privateKeyPath == nil {
                        Text("Unavailable")
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                copyButton("Copy Private Key", systemImage: "lock.doc") {
                    actions.copyPrivateKey(key)
                }
                .disabled(key.privateKeyPath == nil)
                .help(key.privateKeyPath == nil ? L10n.text("This key has no private key file.") : L10n.text("Copy private key to clipboard"))
            }
        }
    }

    private var publicKeyField: some View {
        let shape = RoundedRectangle(cornerRadius: AppSectionMetrics.boxCornerRadius, style: .continuous)
        return Group {
            if let line = key.publicKeyLine {
                SSHPublicKeyField(line: line)
            } else {
                Text("Unavailable")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background {
            shape.fill(Color(nsColor: .textBackgroundColor))
            if colorScheme == .dark {
                shape.fill(Color.primary.opacity(0.12))
            }
        }
        .overlay {
            shape.strokeBorder(Color(nsColor: .separatorColor))
                .allowsHitTesting(false)
        }
    }

    private var publicKeyHelp: String {
        guard key.publicKeyPath != nil else {
            return L10n.text("This key has no public key file.")
        }
        return key.publicKeyLine == nil ? L10n.text("Invalid public key format.") : L10n.text("Copy public key to clipboard")
    }

    private func copyButton(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(width: copyLabelWidth)
                .frame(minHeight: copyLabelMinHeight)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}
