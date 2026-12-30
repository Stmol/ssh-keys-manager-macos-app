import AppKit
import SwiftUI

struct SSHConfigBackupsSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("Backups kept") {
                AppFormMenuPicker(
                    selection: $model.configBackupLimit,
                    items: (SSHConfigBackupLimit.minimum...SSHConfigBackupLimit.maximum).map {
                        AppFormMenuItem(title: backupLimitTitle(for: $0), value: $0)
                    },
                    help: L10n.text("Choose how many config backups to keep")
                )
            }
        } header: {
            Text("SSH Config Backups")
        } footer: {
            Text("Keep incremental copies next to the config file before each overwrite.")
        }
    }

    private func backupLimitTitle(for limit: Int) -> String {
        limit == 0 ? L10n.text("Off") : "\(limit)"
    }
}
