import AppKit
import SwiftUI

/// Toggle row with the label block on the leading edge and a switch vertically
/// centered on the full row height. The switch carries the full setting
/// (title plus description) as its accessibility label.
struct SettingsToggleRow: View {
    let title: String
    let description: String
    let help: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center) {
            SettingsRowLabel(title: title, description: description)
            Spacer(minLength: 0)

            Toggle(isOn: $isOn) {
                Text(accessibilityLabel)
            }
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityLabel(accessibilityLabel)
            .help(help)
        }
    }

    private var accessibilityLabel: String {
        L10n.text("\(title). \(description)")
    }
}
