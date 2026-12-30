import SwiftUI

struct ExternalToolStatusBadge: View {
    let status: ExternalToolStatus

    var body: some View {
        StatusBadge(title: Text(status.title), style: status.isAvailable ? .success : .warning)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("ssh-keygen status: \(status.title)")
    }
}
