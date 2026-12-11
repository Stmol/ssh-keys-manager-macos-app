import SwiftUI

struct EditSSHConfigHostView: View {
    let entry: SSHConfigEntry
    let configPath: String
    let identityFileOptions: [SSHConfigIdentityFileOption]
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    var body: some View {
        SSHConfigHostEditorView(
            mode: .edit,
            configPath: configPath,
            identityFileOptions: identityFileOptions,
            initialHost: entry.host,
            initialProperties: entry.editableProperties,
            onSave: onSave
        )
    }
}

private extension SSHConfigEntry {
    var editableProperties: [SSHConfigHostPropertyValue] {
        fields
            .filter { $0.normalizedName != "host" }
            .map { SSHConfigHostPropertyValue(name: $0.name, value: $0.value) }
    }
}
