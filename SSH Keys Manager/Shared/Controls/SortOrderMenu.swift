import SwiftUI

protocol SortOrderOption: CaseIterable, Identifiable, Equatable {
    var title: String { get }
}

struct SortOrderMenu<Option: SortOrderOption>: View {
    @Binding var sortOrder: Option
    let help: String
    let accessibilityLabel: String

    var body: some View {
        Menu {
            ForEach(Array(Option.allCases)) { order in
                Toggle(order.title, isOn: selectionBinding(for: order))
            }
        } label: {
            Label(accessibilityLabel, systemImage: "arrow.up.arrow.down")
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .frame(width: AppControlMetrics.iconButtonSize, height: AppControlMetrics.iconButtonSize)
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
