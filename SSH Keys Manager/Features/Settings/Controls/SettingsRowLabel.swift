import AppKit
import SwiftUI

/// Title plus secondary description shown under it — the label content of a settings row.
struct SettingsRowLabel: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
