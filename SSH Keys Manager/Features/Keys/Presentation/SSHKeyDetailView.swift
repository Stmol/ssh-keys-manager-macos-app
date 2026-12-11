import SwiftUI

struct SSHKeyDetailView: View {
    let key: SSHKeyItem?
    let emptyState: AppEmptyStateContent
    let isReadOnlyModeEnabled: Bool
    let actions: SSHKeyDetailActions

    var body: some View {
        ZStack {
            if let key {
                SSHKeyDetailContent(
                    key: key,
                    isReadOnlyModeEnabled: isReadOnlyModeEnabled,
                    actions: actions
                )
            } else {
                AppEmptyStateView(content: emptyState)
            }
        }
    }
}
