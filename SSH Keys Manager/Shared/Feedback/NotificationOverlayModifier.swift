import SwiftUI

struct NotificationOverlayModifier: ViewModifier {
    private let duration: Duration

    @Binding private var notification: AppNotification?
    @State private var dismissTask: Task<Void, Never>?
    @State private var hoveredID: UUID?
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
                    .onHover { hovering in
                        guard notification.fixedDuration == nil, self.notification?.id == notification.id else { return }
                        hoveredID = hovering ? notification.id : nil
                        scheduleAutoDismiss()
                    }
                    .id(notification.id)
                    .frame(maxWidth: 420)
                    .padding(.top, 12)
                    .padding(.horizontal, 24)
                    .transition(bannerTransition)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.9), value: notification?.id)
            .onAppear(perform: scheduleAutoDismiss)
            .onChange(of: notification?.id) { _, _ in
                scheduleAutoDismiss()
            }
            .onDisappear {
                hoveredID = nil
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

        guard let notification, hoveredID != notification.id else {
            dismissTask = nil
            return
        }

        let notificationID = notification.id
        dismissTask = Task { @MainActor in
            do {
                try await Task.sleep(for: notification.fixedDuration ?? duration)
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
        hoveredID = nil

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
