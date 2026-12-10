import SwiftUI

struct AppEmptyStateAction {
    let title: String
    let systemImage: String?
    /// Carried through to the rendered button's `.disabled` state: an
    /// empty-state call to action that the current mode forbids (e.g. the
    /// config area's "Add Host Entry…" in read-only mode) stays visible
    /// but disabled — disabled, not hidden, like every other entry point.
    let isEnabled: Bool
    let action: () -> Void

    init(
        title: String,
        systemImage: String? = nil,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isEnabled = isEnabled
        self.action = action
    }
}

struct AppEmptyStateContent {
    let title: String
    let message: String
    let systemImage: String
    let primaryAction: AppEmptyStateAction?

    init(
        title: String,
        message: String,
        systemImage: String,
        primaryAction: AppEmptyStateAction? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.primaryAction = primaryAction
    }
}

struct AppEmptyStateView: View {
    let content: AppEmptyStateContent

    var body: some View {
        ZStack {
            Color.clear

            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 12) {
                    Image(systemName: content.systemImage)
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(.secondary)

                    Text(content.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    Text(content.message)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let primaryAction = content.primaryAction {
                        AppButton(
                            primaryAction.title,
                            systemImage: primaryAction.systemImage,
                            tone: .primary,
                            action: primaryAction.action
                        )
                        .disabled(!primaryAction.isEnabled)
                        .padding(.top, 12)
                    }
                }
                .frame(maxWidth: 360)

                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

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
                            tone: .primary,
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
