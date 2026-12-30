import AppKit
import SwiftUI

struct SSHDirectorySection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SSHDirectoryPathRow(model: model)

            SettingsToggleRow(
                title: L10n.text("Include Subfolders"),
                description: L10n.text("Also list SSH keys stored in folders nested inside the SSH keys directory."),
                help: L10n.text("List keys from subfolders of the SSH keys directory"),
                isOn: $model.includeSubfolders
            )

            if model.includeSubfolders {
                LabeledContent("Subfolders to include") {
                    AppFormMenuPicker(
                        selection: $model.subfolderScope,
                        items: SSHSubfolderScope.allCases.map {
                            AppFormMenuItem(title: $0.title, value: $0)
                        },
                        help: L10n.text("Choose whether to include all subfolders or only selected ones")
                    )
                }

                if model.subfolderScope == .selectedFolders {
                    SSHSubfolderSelectionRow(model: model)
                }
            }
        } header: {
            Text("SSH Keys Directory")
        } footer: {
            Text("The app lists and manages SSH keys from this directory.")
        }
    }
}
