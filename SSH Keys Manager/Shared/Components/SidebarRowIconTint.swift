import AppKit
import SwiftUI

/// The sidebar row icon tint — ONE path for both tabs' rows (one
/// behavior, one path): accent color for every unselected row; the
/// PRIMARY label color for the selected row while the app is active,
/// matching the system's selected-label treatment on the light glass
/// fill; and accent again when the app is inactive (owner revision,
/// sidebar refresh round: the system dims the selected LABEL to the
/// unfocused color, but an explicitly-primary icon does not dim — it
/// measured as a stuck-black artifact on the unfocused fill — so the
/// icon returns to accent, where it stays legible in every state).
/// The label itself keeps the system treatment in all states.
///
/// Focus source: NSApplication's active notifications. Measured on
/// macOS 27.3 (probe app): `scenePhase` NEVER leaves `.active` when
/// the app is deactivated, so it cannot drive this behavior; the
/// didBecomeActive / didResignActive notifications fire exactly when
/// the system flips the label to the unfocused color (the label dims
/// only when the app is inactive — a non-key window of the ACTIVE app
/// keeps full-strength content in AppKit, so the app-level signal
/// matches the label treatment).
struct SidebarRowIconTint: ViewModifier {
    let isSelected: Bool

    @State private var isAppActive = true

    func body(content: Content) -> some View {
        content
            .foregroundStyle(iconColor)
            .onAppear {
                isAppActive = NSApp.isActive
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                isAppActive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                isAppActive = false
            }
    }

    private var iconColor: Color {
        guard isSelected, isAppActive else {
            return .accentColor
        }

        return .primary
    }
}

extension View {
    /// The shared sidebar row icon treatment: accent unless the row is
    /// selected while the app is active (primary).
    func sidebarRowIconTint(isSelected: Bool) -> some View {
        modifier(SidebarRowIconTint(isSelected: isSelected))
    }
}
