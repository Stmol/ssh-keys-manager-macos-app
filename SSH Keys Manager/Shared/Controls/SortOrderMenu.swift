import SwiftUI

protocol SortOrderOption: CaseIterable, Identifiable, Hashable {
    var title: String { get }
}

/// Sort order as a native toolbar menu with a checkmarked inline picker.
struct SortOrderMenu<Option: SortOrderOption>: View {
    @Binding var sortOrder: Option
    let help: String
    let accessibilityLabel: String
    /// `false` renders a text label for use as a submenu inside the
    /// narrow-column "..." pull-down (owner decision, round 6).
    var showsIconOnlyLabel = true

    var body: some View {
        Menu {
            Picker(accessibilityLabel, selection: $sortOrder) {
                ForEach(Array(Option.allCases)) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)
        } label: {
            if showsIconOnlyLabel {
                Label(accessibilityLabel, systemImage: "arrow.up.arrow.down")
                    .labelStyle(.iconOnly)
            } else {
                Label(accessibilityLabel, systemImage: "arrow.up.arrow.down")
            }
        }
        .menuIndicator(showsIconOnlyLabel ? .hidden : .automatic)
        .accessibilityLabel(accessibilityLabel)
        .help(help)
    }
}
