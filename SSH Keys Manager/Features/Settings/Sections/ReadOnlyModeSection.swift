import AppKit
import SwiftUI

struct ReadOnlyModeSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SettingsToggleRow(
                title: L10n.text("Read-only"),
                description: L10n.text("Prevents key generation and changes to existing SSH files."),
                help: L10n.text("Allow viewing, copying, and duplicating keys. Block key generation and changes to existing files."),
                isOn: $model.isReadOnlyModeEnabled
            )
        } header: {
            Text("File Protection")
        }
    }
}
