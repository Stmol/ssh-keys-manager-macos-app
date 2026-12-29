import SwiftUI

struct SSHKeyDetailView: View {
    let key: SSHKeyItem?
    let emptyState: AppEmptyStateContent
    let actions: SSHKeyActions

    var body: some View {
        ZStack {
            if let key {
                SSHKeyDetailContent(
                    key: key,
                    actions: actions
                )
            } else {
                AppEmptyStateView(content: emptyState)
            }
        }
    }
}
