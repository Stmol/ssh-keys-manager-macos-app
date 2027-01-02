import SwiftUI

struct KeyAreaSheetContent: View {
    let sheet: SSHKeysSheet
    let model: AppModel

    var body: some View {
        switch sheet {
        case .generateKey:
            GenerateSSHKeyView(
                sshDirectoryPath: model.sshDirectoryPath,
                isReadOnly: model.isReadOnlyModeEnabled,
                toolStatus: model.sshKeygenStatus,
                isCheckingTool: model.isCheckingSSHKeygen,
                recheck: { model.refreshSSHKeygenStatus() },
                availableKeyName: { baseName in
                    await model.availableKeyName(for: baseName)
                },
                onGenerate: { request in
                    try await model.generateKey(request)
                }
            )
        }
    }
}
