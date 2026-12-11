import SwiftUI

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
