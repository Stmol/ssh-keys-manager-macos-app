import AppKit
import SwiftUI

struct SSHConfigFormattingSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("Indentation") {
                AppFormMenuPicker(
                    selection: $model.hostPropertyIndentation,
                    items: SSHConfigHostPropertyIndentation.allCases.map {
                        AppFormMenuItem(title: $0.title, value: $0)
                    },
                    help: L10n.text("Choose whether Host properties are written with 2 or 4 leading spaces")
                )
            }
        } header: {
            Text("SSH Config Formatting")
        } footer: {
            Text("Choose the indentation used for properties inside Host blocks.")
        }
    }
}
