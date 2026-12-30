import SwiftUI

struct DeleteSSHConfigHostView: View {
    let entry: SSHConfigEntry
    let onDelete: () async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var deleteController = AsyncActionController()

    var body: some View {
        AppSheetScaffold(
            title: L10n.text("Delete Host Entry"),
            subtitle: entry.host,
            systemImage: "trash",
            width: 420,
            confirmTitle: L10n.text("Delete Entry"),
            confirmSystemImage: "trash",
            confirmTone: .destructive,
            confirmDeliberate: true,
            controller: deleteController,
            onConfirm: delete
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Only the Host block starting on line \(entry.lineNumber) will be removed from the SSH config file.")
                    .appSheetSupportingText()
                    .foregroundStyle(.secondary)

                if let errorMessage = deleteController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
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
