import SwiftUI

protocol SortOrderOption: CaseIterable, Identifiable, Equatable {
    var title: String { get }
}

struct SortOrderMenu<Option: SortOrderOption>: View {
    @Binding var sortOrder: Option
    let help: String
    let accessibilityLabel: String

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Label(accessibilityLabel, systemImage: "arrow.up.arrow.down")
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .frame(width: AppControlMetrics.iconButtonSize, height: AppControlMetrics.iconButtonSize)
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            SortOrderOptionsPopover(
                sortOrder: $sortOrder,
                isPresented: $isPresented
            )
        }
        .help(help)
    }
}

private struct SortOrderOptionsPopover<Option: SortOrderOption>: View {
    @Binding var sortOrder: Option
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(Option.allCases)) { order in
                AppPopoverOptionButton(
                    title: order.title,
                    isSelected: sortOrder == order
                ) {
                    sortOrder = order
                    isPresented = false
                }
            }
        }
        .padding(.vertical, 6)
        .frame(width: 190)
    }
}
