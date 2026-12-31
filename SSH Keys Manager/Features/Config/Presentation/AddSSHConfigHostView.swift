import SwiftUI

struct AddSSHConfigHostView: View {
    let configPath: String
    let localKeys: SSHLocalKeySource
    let loadAgentOptions: ([String]) async -> [SSHAgentSource]
    let previewIdentitiesOnly: (SSHConfigHostSaveRequest) async -> UUID?
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    var body: some View {
        SSHConfigHostEditorView(
            mode: .add,
            configPath: configPath,
            localKeys: localKeys,
            loadAgentOptions: loadAgentOptions,
            previewIdentitiesOnly: previewIdentitiesOnly,
            initialHost: "",
            initialProperties: [
                .init(name: "HostName"),
                .init(name: "User"),
                .init(name: "Port")
            ],
            onSave: onSave
        )
    }
}
