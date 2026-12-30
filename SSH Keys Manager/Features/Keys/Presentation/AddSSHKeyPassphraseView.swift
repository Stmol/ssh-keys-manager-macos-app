import SwiftUI

struct AddSSHKeyPassphraseView: View {
    let keyName: String
    let onSave: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var submitController = AsyncActionController()

    var body: some View {
        AppSheetScaffold(
            title: L10n.text("Add Passphrase"),
            subtitle: keyName,
            systemImage: "lock",
            width: 460,
            confirmTitle: L10n.text("Add"),
            canConfirm: canSave,
            controller: submitController,
            onConfirm: save
        ) {
            VStack(alignment: .leading, spacing: 12) {
                AppFormCapsule {
                    GridRow {
                        AppFormFieldLabel(title: L10n.text("Passphrase"))
                        AppFormTextField(L10n.text("Passphrase"), text: $passphrase, inputMode: .secure, showsLabel: false)
                    }

                    AppFormCapsuleDivider()

                    GridRow {
                        AppFormFieldLabel(title: L10n.text("Confirm passphrase"))
                        AppFormTextField(L10n.text("Confirm passphrase"), text: $confirmPassphrase, inputMode: .secure, showsLabel: false)
                    }
                }

                if !passphrasesMatch {
                    FormErrorText(message: L10n.text("Passphrases do not match."))
                }

                if let errorMessage = submitController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    private var passphrasesMatch: Bool {
        passphrase == confirmPassphrase
    }

    private var canSave: Bool {
        !passphrase.isEmpty
            && passphrasesMatch
            && !submitController.isPerforming
    }

    private func save() {
        guard canSave else {
            return
        }

        submitController.run(
            operation: {
                try await onSave(passphrase)
            },
            onSuccess: dismiss.callAsFunction
        )
    }
}
