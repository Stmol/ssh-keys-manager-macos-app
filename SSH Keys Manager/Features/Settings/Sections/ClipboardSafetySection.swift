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
                    help: L10n.text("Choose when private key clipboard copies are cleared")
                )
            }

            SettingsToggleRow(
                title: L10n.text("Confirm before copying private keys"),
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
            ? L10n.text("Off until the app restarts. Turn this on to resume confirmations now.")
            : L10n.text("Show a confirmation dialog before copying a private key to the clipboard.")
    }

    private func clipboardClearTitle(for seconds: Int) -> String {
        if seconds == 0 {
            return L10n.text("Disabled")
        }
        if seconds.isMultiple(of: 60) {
            return L10n.text("\(seconds / 60) minutes")
        }
        return L10n.text("\(seconds) seconds")
    }
}
