import SwiftUI

struct ConfigSheetContent: View {
    let sheet: SSHConfigSheet
    let model: AppModel

    var body: some View {
        switch sheet {
        case .add:
            AddSSHConfigHostView(
                configPath: SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath),
                identityFileOptions: model.availableIdentityFileOptions,
                loadAgentOptions: model.loadAgentIdentityFileOptions,
                onSave: model.addConfigHost
            )
        case .edit(let entry):
            EditSSHConfigHostView(
                entry: entry,
                configPath: SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath),
                identityFileOptions: model.availableIdentityFileOptions,
                loadAgentOptions: model.loadAgentIdentityFileOptions,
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
