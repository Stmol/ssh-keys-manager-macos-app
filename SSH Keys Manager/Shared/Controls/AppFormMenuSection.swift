import SwiftUI

/// A group of menu items with an optional header.
struct AppFormMenuSection<SelectionValue: Hashable>: Identifiable {
    let title: String?
    let items: [AppFormMenuItem<SelectionValue>]

    var id: String {
        title ?? ""
    }
}
