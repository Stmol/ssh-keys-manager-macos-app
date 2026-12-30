import AppKit
import SwiftUI

struct ExternalToolRow: View {
    let tool: ExternalTool
    let path: String
    let onChoose: () -> Void
    let onReset: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SSHDirectoryPathLabel(path: ExternalToolPath.displayPath(for: path))
            AppButton(L10n.text("Choose..."), systemImage: "folder", action: onChoose)
                .help("Choose the ssh-keygen binary")
            AppButton(L10n.text("Reset"), systemImage: "arrow.counterclockwise", action: onReset)
                .disabled(path == tool.defaultPath)
                .help("Reset to the default system path")
        }
    }
}
