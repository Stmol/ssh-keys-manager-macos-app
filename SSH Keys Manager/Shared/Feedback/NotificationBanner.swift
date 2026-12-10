import SwiftUI

enum AppNotificationKind {
    case success
    case warning
    case danger

    var systemImage: String {
        switch self {
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .danger:
            return "xmark.circle.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .success:
            return .green
        case .warning:
            return .orange
        case .danger:
            return .red
        }
    }

    var accessibilityName: String {
        switch self {
        case .success:
            return "Success"
        case .warning:
            return "Warning"
        case .danger:
            return "Error"
        }
    }
}

struct AppNotification: Identifiable, Equatable {
    let id: UUID
    let message: String
    let kind: AppNotificationKind

    init(id: UUID = UUID(), message: String, kind: AppNotificationKind) {
        self.id = id
        self.message = message
        self.kind = kind
    }
}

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
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .frame(maxWidth: 420, alignment: .center)
        }
        .buttonStyle(.plain)
        // Interactive glass: the banner is a click-to-dismiss control, and
        // interactive glass is what marks a glass surface as responsive
        // (hover highlight, pointer feedback).
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel("\(notification.kind.accessibilityName). \(notification.message)")
        .accessibilityHint("Dismisses the notification")
        .help("Dismiss")
    }
}

struct NotificationOverlayModifier: ViewModifier {
    private let duration: Duration

    @Binding private var notification: AppNotification?
    @State private var dismissTask: Task<Void, Never>?
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(notification: Binding<AppNotification?>, duration: Duration = .seconds(2.5)) {
        _notification = notification
        self.duration = duration
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let notification {
                    NotificationBannerView(notification: notification) {
                        dismissNow()
                    }
                    .id(notification.id)
                    .padding(.top, 12)
                    .padding(.horizontal, 24)
                    .transition(bannerTransition)
                    .onHover { hovering in
                        // Hover pauses the auto-dismiss; the full duration
                        // restarts when the pointer leaves, so the banner is
                        // never cut short while being read.
                        isHovered = hovering
                        if hovering {
                            dismissTask?.cancel()
                        } else {
                            scheduleAutoDismiss()
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.9), value: notification?.id)
            .onAppear(perform: scheduleAutoDismiss)
            .onChange(of: notification?.id) { _, _ in
                scheduleAutoDismiss()
            }
            .onDisappear {
                dismissTask?.cancel()
                dismissTask = nil
            }
    }

    /// With Reduce Motion the banner fades in place; otherwise it slides from
    /// the top edge and fades.
    private var bannerTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }

        return .move(edge: .top).combined(with: .opacity)
    }

    private func scheduleAutoDismiss() {
        dismissTask?.cancel()

        guard let notification, !isHovered else {
            dismissTask = nil
            return
        }

        let notificationID = notification.id
        dismissTask = Task { @MainActor in
            do {
                try await Task.sleep(for: duration)
            } catch {
                return
            }

            guard self.notification?.id == notificationID else {
                return
            }

            self.dismissNow()
        }
    }

    private func dismissNow() {
        dismissTask?.cancel()
        dismissTask = nil
        isHovered = false

        withAnimation(dismissAnimation) {
            notification = nil
        }
    }

    private var dismissAnimation: Animation? {
        if reduceMotion {
            return .easeInOut(duration: 0.15)
        }

        return .spring(response: 0.3, dampingFraction: 0.92)
    }
}

extension View {
    func notificationOverlay(
        _ notification: Binding<AppNotification?>,
        duration: Duration = .seconds(2.5)
    ) -> some View {
        modifier(NotificationOverlayModifier(notification: notification, duration: duration))
    }
}

#Preview("Success Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            message: "Copied public key",
            kind: .success
        )
    )
}

#Preview("Danger Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            message: "Unable to delete key: permission denied",
            kind: .danger
        )
    )
}

#Preview("Warning Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            message: "Operation is unavailable.",
            kind: .warning
        )
    )
}

#Preview("Long Notification") {
    NotificationPreviewHost(
        notification: AppNotification(
            message: "Duplicated key, but could not refresh SSH keys: the selected directory is unavailable.",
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
