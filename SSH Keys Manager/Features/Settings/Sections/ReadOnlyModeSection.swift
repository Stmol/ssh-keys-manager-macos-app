import AppKit
import SwiftUI

struct ReadOnlyModeSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SettingsToggleRow(
                title: L10n.text("Read-only"),
                description: L10n.text("Prevents editing, overwriting, renaming, or deleting existing SSH files."),
                help: L10n.text("Allow viewing, copying, and creating new key files while blocking destructive file changes."),
                isOn: $model.isReadOnlyModeEnabled
            )
        } header: {
            Text("File Protection")
        }
    }
}
