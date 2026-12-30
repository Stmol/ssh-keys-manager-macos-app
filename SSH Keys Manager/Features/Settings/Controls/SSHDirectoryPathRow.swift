import AppKit
import SwiftUI

struct SSHDirectoryPathRow: View {
    @Bindable var model: AppModel
    @State private var selectionError: AppModel.PathSelectionError?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SSHDirectoryPathLabel(path: SSHWorkspacePath.displayPath(for: model.sshDirectoryPath))
            Spacer(minLength: 0)

            if model.isChangingSSHDirectory {
                ProgressView()
                    .controlSize(.small)
            }

            ChooseFolderButton(isDisabled: model.isChangingSSHDirectory) {
                chooseFolder()
            }
        }

        if let selectionError {
            ExternalToolWarning(message: selectionError.message())
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = L10n.text("Choose SSH Directory")
        panel.message = L10n.text("Select the directory that contains SSH keys and the SSH config file.")
        panel.prompt = L10n.text("Use Directory")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(filePath: model.sshDirectoryPath, directoryHint: .isDirectory)

        guard panel.runModal() == .OK, let selectedURL = panel.urls.first else {
            return
        }

        Task {
            selectionError = await model.changeSSHDirectory(to: selectedURL.path)
        }
    }
}
