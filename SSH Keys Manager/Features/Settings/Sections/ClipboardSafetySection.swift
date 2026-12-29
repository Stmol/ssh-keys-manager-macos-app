import AppKit
import SwiftUI

struct ClipboardSafetySection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("Clear delay") {
                AppFormMenuPicker(
                    selection: $model.clipboardClearSeconds,
                    items: AppPreferences.allowedClipboardClearSeconds.map {
                        AppFormMenuItem(title: clipboardClearTitle(for: $0), value: $0)
                    },
                    help: "Choose when private key clipboard copies are cleared"
                )
            }

            SettingsToggleRow(
                title: "Confirm before copying private keys",
                description: confirmationDescription,
                help: confirmationDescription,
                isOn: $model.confirmPrivateKeyCopy
            )
        } header: {
            Text("Clipboard Safety")
        } footer: {
            Text("Private key copies are cleared from the clipboard after this delay, unless you've already copied something else. If you quit the app before the timer fires, the clipboard will not be cleared.")
        }
    }

    private var confirmationDescription: String {
        model.isPrivateKeyCopyConfirmationSuppressed
            ? "Off until the app restarts. Turn this on to resume confirmations now."
            : "Show a confirmation dialog before copying a private key to the clipboard."
    }

    private func clipboardClearTitle(for seconds: Int) -> String {
        switch seconds {
        case 0:
            "Disabled"
        case 30:
            "30 seconds"
        case 60:
            "1 minute"
        case 120:
            "2 minutes"
        case 300:
            "5 minutes"
        default:
            "\(seconds) seconds"
        }
    }
}
