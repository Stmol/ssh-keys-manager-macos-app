import SwiftUI

struct ConfigSheetContent: View {
    let sheet: SSHConfigSheet
    let model: AppModel

    private var localKeys: SSHLocalKeySource {
        SSHLocalKeySource(options: model.availableIdentityFileOptions, isLoading: model.isLoadingKeys, refresh: model.loadKeys)
    }

    var body: some View {
        switch sheet {
        case .add:
            AddSSHConfigHostView(
                configPath: SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath),
                localKeys: localKeys,
                loadAgentOptions: model.loadAgentIdentityFileOptions,
                previewIdentitiesOnly: { request in
                    await model.configStorage.previewIdentitiesOnly(
                        request, inDirectory: model.sshDirectoryPath, editingLine: nil
                    )
                },
                onSave: model.addConfigHost
            )
        case .edit(let entry):
            EditSSHConfigHostView(
                entry: entry,
                configPath: SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath),
                localKeys: localKeys,
                loadAgentOptions: model.loadAgentIdentityFileOptions,
                previewIdentitiesOnly: { request in
                    await model.configStorage.previewIdentitiesOnly(
                        request, inDirectory: model.sshDirectoryPath, editingLine: entry.lineNumber
                    )
                },
                onSave: { request in
                    try await model.updateConfigHost(entry, with: request)
                }
            )
        case .delete(let entry):
            DeleteSSHConfigHostView(entry: entry) {
                try await model.deleteConfigHost(entry)
            }
        }
    }
}
