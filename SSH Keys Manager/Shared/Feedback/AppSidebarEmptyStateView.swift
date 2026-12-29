import SwiftUI

/// Sidebar-scale empty state (HIG M2): the compact counterpart of
/// `AppEmptyStateView` for the narrow content column — same content model,
/// tighter maxWidth, smaller glyph. Renders in place of the sidebar list
/// when nothing is displayed: a workspace with nothing in it yet invites
/// the next action through the content's primary action; a filter or
/// search that matches nothing gets the hint only (no call to action —
/// the next action is to adjust the filter, which the sidebar already
/// offers).
struct AppSidebarEmptyStateView: View {
    let content: AppEmptyStateContent

    var body: some View {
        ZStack {
            Color.clear

            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 12) {
                    Image(systemName: content.systemImage)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(.secondary)

                    Text(content.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    Text(content.message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let primaryAction = content.primaryAction {
                        AppButton(
                            primaryAction.title,
                            systemImage: primaryAction.systemImage,
                            tone: .contentPrimary,
                            action: primaryAction.action
                        )
                        .disabled(!primaryAction.isEnabled)
                    }
                }
                .frame(maxWidth: 240)

                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
