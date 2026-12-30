import SwiftUI

struct SSHKeyDetailContent: View {
    let key: SSHKeyItem
    let actions: SSHKeyActions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                InfoCard {
                    DetailTitle(
                        title: key.name,
                        subtitle: key.displayComment,
                        systemImage: "key.viewfinder"
                    )
                }

                SSHKeyMetadataCard(key: key, actions: actions)
                SSHKeyActionsView(key: key, actions: actions)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
