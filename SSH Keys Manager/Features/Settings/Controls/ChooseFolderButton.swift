import AppKit
import SwiftUI

struct ChooseFolderButton: View {
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        AppButton(L10n.text("Choose Folder..."), systemImage: "folder", action: action)
            .disabled(isDisabled)
            .help("Choose the SSH workspace directory")
    }
}
