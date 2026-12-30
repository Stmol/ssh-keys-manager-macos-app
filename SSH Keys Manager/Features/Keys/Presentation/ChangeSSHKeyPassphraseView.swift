import SwiftUI

struct ChangeSSHKeyPassphraseView: View {
    let keyName: String
    let onSave: (String, String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var oldPassphrase = ""
    @State private var newPassphrase = ""
    @State private var confirmNewPassphrase = ""
    @State private var submitController = AsyncActionController()

    var body: some View {
        AppSheetScaffold(
            title: L10n.text("Change Passphrase"),
            subtitle: keyName,
            systemImage: "key.horizontal",
            width: 460,
            confirmTitle: L10n.text("Change"),
            canConfirm: canSave,
            controller: submitController,
            onConfirm: save
        ) {
            VStack(alignment: .leading, spacing: 12) {
                AppFormCapsule {
                    GridRow {
                        AppFormFieldLabel(title: L10n.text("Current passphrase"))
                        AppFormTextField(L10n.text("Current passphrase"), text: $oldPassphrase, inputMode: .secure, showsLabel: false)
                    }

                    AppFormCapsuleDivider()

                    GridRow {
                        AppFormFieldLabel(title: L10n.text("New passphrase"))
                        AppFormTextField(L10n.text("New passphrase"), text: $newPassphrase, inputMode: .secure, showsLabel: false)
                    }

                    AppFormCapsuleDivider()

                    GridRow {
                        AppFormFieldLabel(title: L10n.text("Confirm new passphrase"))
                        AppFormTextField(L10n.text("Confirm new passphrase"), text: $confirmNewPassphrase, inputMode: .secure, showsLabel: false)
                    }
                }

                if !newPassphrasesMatch {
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

    private var newPassphrasesMatch: Bool {
        newPassphrase == confirmNewPassphrase
    }

    private var canSave: Bool {
        !oldPassphrase.isEmpty
            && !newPassphrase.isEmpty
            && newPassphrasesMatch
            && !submitController.isPerforming
    }

    private func save() {
        guard canSave else {
            return
        }

        submitController.run(
            operation: {
                try await onSave(oldPassphrase, newPassphrase)
            },
            onSuccess: dismiss.callAsFunction
        )
    }
}
