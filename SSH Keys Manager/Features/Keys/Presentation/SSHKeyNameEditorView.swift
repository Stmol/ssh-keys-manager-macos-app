import SwiftUI

struct SSHKeyNameEditorView: View {
    let mode: SSHKeyNameEditMode
    let key: SSHKeyItem
    let onSave: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var submitController = AsyncActionController()

    init(mode: SSHKeyNameEditMode, key: SSHKeyItem, onSave: @escaping (String) async throws -> Void) {
        self.mode = mode
        self.key = key
        self.onSave = onSave
        _name = State(initialValue: mode.initialName(for: key))
    }

    var body: some View {
        AppSheetScaffold(
            title: mode.title,
            subtitle: key.name,
            systemImage: mode.systemImage,
            width: 420,
            confirmTitle: mode.actionTitle,
            canConfirm: canSave,
            controller: submitController,
            onConfirm: save
        ) {
            VStack(alignment: .leading, spacing: 12) {
                AppFormCapsule {
                    GridRow {
                        AppFormFieldLabel(title: mode.textFieldPrompt)
                        AppFormTextField(mode.textFieldPrompt, text: $name, showsLabel: false)
                    }
                }

                FormHintText(text: mode.description(for: key))

                if SSHKeyItem.isReservedFileName(name.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    FormErrorText(message: SSHKeyItem.reservedNameMessage)
                } else if let errorMessage = submitController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    private var canSave: Bool {
        key.canUseReplacementName(name) && !submitController.isPerforming
    }

    private func save() {
        guard canSave else {
            return
        }

        submitController.run(
            operation: {
                try await onSave(name)
            },
            onSuccess: dismiss.callAsFunction
        )
    }
}
