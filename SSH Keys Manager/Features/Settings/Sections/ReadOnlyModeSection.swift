import AppKit
import SwiftUI

struct ReadOnlyModeSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SettingsToggleRow(
                title: "Read-only",
                description: "Prevents editing, overwriting, renaming, or deleting existing SSH files.",
                help: "Allow viewing, copying, and creating new key files while blocking destructive file changes.",
                isOn: $model.isReadOnlyModeEnabled
            )
        } header: {
            Text("File Protection")
        }
    }
}
