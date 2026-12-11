import SwiftUI

struct AddSSHConfigHostView: View {
    let configPath: String
    let identityFileOptions: [SSHConfigIdentityFileOption]
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    var body: some View {
        SSHConfigHostEditorView(
            mode: .add,
            configPath: configPath,
            identityFileOptions: identityFileOptions,
            initialHost: "",
            initialProperties: [
                .init(name: "HostName"),
                .init(name: "User"),
                .init(name: "Port"),
                .init(name: "IdentityFile")
            ],
            onSave: onSave
        )
    }
}
