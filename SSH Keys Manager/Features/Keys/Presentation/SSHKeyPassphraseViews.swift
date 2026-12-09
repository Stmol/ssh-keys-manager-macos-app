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
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: "Change Passphrase",
                subtitle: keyName,
                systemImage: "key.horizontal"
            )

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                AppFormRow(label: "Current passphrase", labelColumn: 140) {
                    AppFormTextField("Current passphrase", text: $oldPassphrase, inputMode: .secure, showsLabel: false)
                }

                AppFormRow(label: "New passphrase", labelColumn: 140) {
                    AppFormTextField("New passphrase", text: $newPassphrase, inputMode: .secure, showsLabel: false)
                }

                AppFormRow(label: "Confirm new passphrase", labelColumn: 140) {
                    AppFormTextField("Confirm new passphrase", text: $confirmNewPassphrase, inputMode: .secure, showsLabel: false)
                }

                if !newPassphrasesMatch {
                    AppFormRow(label: "", labelColumn: 140) {
                        FormErrorText(message: "Passphrases do not match.")
                    }
                }

                if let errorMessage = submitController.errorMessage {
                    AppFormRow(label: "", labelColumn: 140) {
                        FormErrorText(message: errorMessage)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            Divider()

            HStack {
                if submitController.isPerforming {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer()

                AppButton("Cancel", action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)
                    .disabled(submitController.isPerforming)

                AppButton("Change", tone: .primary, action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 460)
        .disabled(submitController.isPerforming)
        .onDisappear {
            submitController.cancel()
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

struct AddSSHKeyPassphraseView: View {
    let keyName: String
    let onSave: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var submitController = AsyncActionController()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: "Add Passphrase",
                subtitle: keyName,
                systemImage: "lock"
            )

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                AppFormRow(label: "Passphrase") {
                    AppFormTextField("Passphrase", text: $passphrase, inputMode: .secure, showsLabel: false)
                }

                AppFormRow(label: "Confirm passphrase") {
                    AppFormTextField("Confirm passphrase", text: $confirmPassphrase, inputMode: .secure, showsLabel: false)
                }

                if !passphrasesMatch {
                    AppFormRow(label: "") {
                        FormErrorText(message: "Passphrases do not match.")
                    }
                }

                if let errorMessage = submitController.errorMessage {
                    AppFormRow(label: "") {
                        FormErrorText(message: errorMessage)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            Divider()

            HStack {
                if submitController.isPerforming {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer()

                AppButton("Cancel", action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)
                    .disabled(submitController.isPerforming)

                AppButton("Add", tone: .primary, action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 460)
        .disabled(submitController.isPerforming)
        .onDisappear {
            submitController.cancel()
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
