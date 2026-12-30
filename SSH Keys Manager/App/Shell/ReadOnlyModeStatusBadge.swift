import SwiftUI

struct ReadOnlyModeStatusBadge: View {
    let disableReadOnlyMode: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: disableReadOnlyMode) {
            StatusBadge(title: Text("Read-only"), style: isHovered ? .dismiss : .success)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Turn off read-only mode")
        .accessibilityLabel("Turn off read-only mode")
    }
}
