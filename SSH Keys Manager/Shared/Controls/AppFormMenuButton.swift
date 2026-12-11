import Observation
import SwiftUI

struct AppFormMenuButton<SelectionValue: Hashable>: View {
    let title: String
    let systemImage: String?
    let items: [AppFormMenuItem<SelectionValue>]
    var help: String?
    let onSelect: (SelectionValue) -> Void

    var body: some View {
        Menu {
            ForEach(items) { item in
                Button(item.title) {
                    onSelect(item.value)
                }
            }
        } label: {
            if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .help(help ?? "")
        .accessibilityLabel(help ?? title)
    }
}
