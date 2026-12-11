import Observation
import SwiftUI

struct AppFormMenuPicker<SelectionValue: Hashable>: View {
    @Binding var selection: SelectionValue

    let items: [AppFormMenuItem<SelectionValue>]
    var help: String?

    init(
        selection: Binding<SelectionValue>,
        items: [AppFormMenuItem<SelectionValue>],
        help: String? = nil
    ) {
        _selection = selection
        self.items = items
        self.help = help
    }

    var body: some View {
        Picker(selection: $selection) {
            ForEach(items) { item in
                Text(item.title)
                    .tag(item.value)
            }
        } label: {
            Text(selectedTitle)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .help(help ?? "")
    }

    private var selectedTitle: String {
        items.first { $0.value == selection }?.title ?? String(describing: selection)
    }
}
