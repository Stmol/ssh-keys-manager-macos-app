import SwiftUI

struct EditSSHConfigHostView: View {
    let entry: SSHConfigEntry
    let configPath: String
    let localKeys: SSHLocalKeySource
    let loadAgentOptions: ([String]) async -> [SSHAgentSource]
    let previewIdentitiesOnly: (SSHConfigHostSaveRequest) async -> UUID?
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    var body: some View {
        SSHConfigHostEditorView(
            mode: .edit,
            configPath: configPath,
            localKeys: localKeys,
            loadAgentOptions: loadAgentOptions,
            previewIdentitiesOnly: previewIdentitiesOnly,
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
