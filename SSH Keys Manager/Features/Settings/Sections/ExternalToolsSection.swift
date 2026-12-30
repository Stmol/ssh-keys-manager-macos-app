import AppKit
import SwiftUI

struct ExternalToolsSection: View {
    @Bindable var model: AppModel
    @State private var selectionError: AppModel.PathSelectionError?
    @State private var isValidating = false

    var body: some View {
        Section {
            LabeledContent("SSH Keygen Binary") {
                ExternalToolStatusBadge(status: model.sshKeygenStatus)
            }

            ExternalToolRow(
                tool: .sshKeygen,
                path: model.sshKeygenPath,
                onChoose: chooseSSHKeygen,
                onReset: {
                    updatePath { await model.resetSSHKeygenPath() }
                }
            )
            .disabled(isValidating)

            if let warningMessage = selectionError?.message() ?? model.sshKeygenStatus.warningMessage {
                ExternalToolWarning(message: warningMessage)
            }
        } header: {
            Text("External Tools")
        } footer: {
            Text("Choose the binaries used for SSH operations when they are not available at the default system path.")
        }
    }

    private func chooseSSHKeygen() {
        let panel = NSOpenPanel()
        panel.title = L10n.text("Choose ssh-keygen Binary")
        panel.message = L10n.text("Select the ssh-keygen executable used to generate keys and change passphrases.")
        panel.prompt = L10n.text("Use Binary")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(filePath: model.sshKeygenPath).deletingLastPathComponent()

        guard panel.runModal() == .OK, let selectedURL = panel.urls.first else {
            return
        }

        updatePath { await model.setSSHKeygenPath(selectedURL.path) }
    }

    private func updatePath(_ validate: @escaping @MainActor () async -> AppModel.PathSelectionError?) {
        isValidating = true
        Task {
            selectionError = await validate()
            isValidating = false
        }
    }
}
