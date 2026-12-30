import SwiftUI

struct EditSSHConfigHostView: View {
    let entry: SSHConfigEntry
    let configPath: String
    let identityFileOptions: [SSHConfigIdentityFileOption]
    let loadAgentOptions: () async -> [SSHConfigIdentityFileOption]
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    var body: some View {
        SSHConfigHostEditorView(
            mode: .edit,
            configPath: configPath,
            identityFileOptions: identityFileOptions,
            loadAgentOptions: loadAgentOptions,
            initialHost: entry.host,
            initialProperties: entry.editableProperties,
            onSave: onSave
        )
    }
}

extension SSHConfigEntry {
    var editableProperties: [SSHConfigHostPropertyValue] {
        fields
            .filter { $0.normalizedName != "host" }
            .map { SSHConfigHostPropertyValue(name: $0.name, value: $0.value) }
    }
}
