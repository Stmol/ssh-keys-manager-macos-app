import SwiftUI

protocol SortOrderOption: CaseIterable, Identifiable, Equatable {
    var title: String { get }
}

/// Sort order as a native toolbar menu with checkmarked toggles.
struct SortOrderMenu<Option: SortOrderOption>: View {
    @Binding var sortOrder: Option
    let help: String
    let accessibilityLabel: String
    /// `false` renders a text label for use as a submenu inside the
    /// narrow-column "..." pull-down (owner decision, round 6).
    var showsIconOnlyLabel = true

    var body: some View {
        Menu {
            ForEach(Array(Option.allCases)) { order in
                Toggle(order.title, isOn: selectionBinding(for: order))
            }
        } label: {
            if showsIconOnlyLabel {
                Label(accessibilityLabel, systemImage: "arrow.up.arrow.down")
                    .labelStyle(.iconOnly)
            } else {
                Label(accessibilityLabel, systemImage: "arrow.up.arrow.down")
            }
        }
        .menuIndicator(showsIconOnlyLabel ? .hidden : .automatic)
        .help(help)
    }

    private func selectionBinding(for order: Option) -> Binding<Bool> {
        Binding(
            get: { sortOrder == order },
            set: { isSelected in
                if isSelected {
                    sortOrder = order
                }
            }
        )
    }
}
