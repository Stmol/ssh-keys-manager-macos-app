import SwiftUI

struct DeleteSSHKeyConfirmationView: View {
    let key: SSHKeyItem
    let onDelete: () async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var deleteController = AsyncActionController()

    var body: some View {
        AppSheetScaffold(
            title: deleteTitle,
            subtitle: key.name,
            systemImage: "trash",
            width: 460,
            confirmTitle: deleteActionTitle,
            confirmTone: .destructive,
            confirmDeliberate: true,
            controller: deleteController,
            onConfirm: delete
        ) {
            VStack(alignment: .leading, spacing: 16) {
                Text(deleteDescription)
                    .appSheetSupportingText()
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(pathsToDelete, id: \.self) { path in
                        Text(path)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                .quaternary,
                                in: .rect(cornerRadius: AppSectionMetrics.boxCornerRadius, style: .continuous)
                            )
                    }
                }

                if let errorMessage = deleteController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    private var deleteTitle: String {
        switch key.kind {
        case .completePair:
            return L10n.text("Delete Keys")
        case .privateKey, .publicKey:
            return L10n.text("Delete Key")
        }
    }

    private var deleteActionTitle: String {
        switch key.kind {
        case .completePair:
            return L10n.text("Delete Both")
        case .privateKey, .publicKey:
            return L10n.text("Delete")
        }
    }

    private var deleteDescription: String {
        switch key.kind {
        case .completePair:
            return L10n.text("This action permanently removes both key files from disk.")
        case .privateKey:
            return L10n.text("This action permanently removes the private key file from disk.")
        case .publicKey:
            return L10n.text("This action permanently removes the public key file from disk.")
        }
    }

    private var pathsToDelete: [String] {
        switch key.kind {
        case .completePair:
            return [key.privateKeyPath, key.publicKeyPath].compactMap { $0 }
        case .privateKey, .publicKey:
            return [key.filePath]
        }
    }

    private func delete() {
        guard !deleteController.isPerforming else {
            return
        }

        deleteController.run(
            operation: {
                try await onDelete()
            },
            onSuccess: dismiss.callAsFunction
        )
    }
}
