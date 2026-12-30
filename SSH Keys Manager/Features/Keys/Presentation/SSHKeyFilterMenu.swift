import SwiftUI

/// Keys-area list filter as a native menu with a checkmarked inline picker.
struct SSHKeyFilterMenu: View {
    @Binding var selectedList: SSHKeyListKind
    let completePairCount: Int
    let otherKeyCount: Int
    /// `false` renders a text label for use as a submenu inside the
    /// narrow-column "..." pull-down (owner decision, round 6).
    var showsIconOnlyLabel = true

    var body: some View {
        Menu {
            Picker("Filter SSH keys", selection: $selectedList) {
                Text("All (\(completePairCount + otherKeyCount))")
                    .tag(SSHKeyListKind.all)
                Text("Complete Pairs (\(completePairCount))")
                    .tag(SSHKeyListKind.completePairs)
                Text("Other Files (\(otherKeyCount))")
                    .tag(SSHKeyListKind.otherKeys)
            }
            .pickerStyle(.inline)
        } label: {
            if showsIconOnlyLabel {
                Label("Filter SSH keys", systemImage: "line.3.horizontal.decrease.circle")
                    .labelStyle(.iconOnly)
            } else {
                Label("Filter SSH keys", systemImage: "line.3.horizontal.decrease.circle")
            }
        }
        .menuIndicator(showsIconOnlyLabel ? .hidden : .automatic)
        .accessibilityLabel("Filter SSH keys")
        .help("Filter SSH keys")
    }
}
