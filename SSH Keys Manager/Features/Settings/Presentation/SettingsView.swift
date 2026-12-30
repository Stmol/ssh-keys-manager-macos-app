import AppKit
import SwiftUI

struct SettingsView: View {
    static let windowID = "settings"
    static var windowTitle: String { L10n.text("SSH Keys Manager Settings") }

    @Bindable var model: AppModel

    var body: some View {
        Form {
            ReadOnlyModeSection(model: model)
            ClipboardSafetySection(model: model)
            MenuBarSection(model: model)
            SSHDirectorySection(model: model)
            SSHConfigFormattingSection(model: model)
            SSHConfigBackupsSection(model: model)
            ExternalToolsSection(model: model)

            Section {
                // Centered horizontally (owner decision, PR #17 remark 6):
                // no Spacer — the footer fills the form width and centers
                // its content.
                SettingsFooterAttribution()
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Self.windowTitle)
        .frame(
            minWidth: SettingsWindowMetrics.minWidth,
            idealWidth: SettingsWindowMetrics.maxWidth,
            maxWidth: SettingsWindowMetrics.maxWidth,
            minHeight: SettingsWindowMetrics.minHeight
        )
        .onAppear {
            model.refreshSSHKeygenStatus()
        }
        .task {
            await model.refreshAvailableSubfolders()
        }
    }
}

