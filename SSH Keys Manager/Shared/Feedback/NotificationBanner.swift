import SwiftUI

/// The app's single custom glass surface (`02-design-system.md` §5): a capsule
/// of regular Liquid Glass with a status-colored icon and a monochrome label.
/// Clicking the banner dismisses it, so it is a real button — keyboard and
/// assistive-tech reachable, never a tap gesture.
struct NotificationBannerView: View {
    let notification: AppNotification
    let onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: notification.kind.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(notification.kind.tintColor)
                    .frame(width: 18, height: 18)

                Text(notification.message)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        // Interactive glass: the banner is a click-to-dismiss control, and
        // interactive glass is what marks a glass surface as responsive
        // (hover highlight, pointer feedback).
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel("\(notification.kind.accessibilityName). \(notification.message)")
        .accessibilityHint("Dismisses the notification")
        .help("\(notification.message)\nDismiss")
    }
}

#Preview("Success Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            localizedMessage: "Copied to clipboard",
            kind: .success
        )
    )
}

#Preview("Danger Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            localizedMessage: "Couldn’t copy to the clipboard. Try again.",
            kind: .danger
        )
    )
}

#Preview("Warning Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            localizedMessage: "Operation is unavailable.",
            kind: .warning
        )
    )
}

#Preview("Long Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            localizedMessage: "Couldn’t read the private key. Check the file and its permissions.",
            kind: .danger
        )
    )
}

private struct NotificationPreviewHost: View {
    @State private var notification: AppNotification?

    init(notification: AppNotification) {
        _notification = State(initialValue: notification)
    }

    var body: some View {
        Color(nsColor: .windowBackgroundColor)
            .frame(width: 520, height: 220)
            .notificationOverlay($notification)
    }
}
