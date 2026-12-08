import SwiftUI

/// Deprecated: custom press feedback. Kept only for `HeaderTabsView` and the sidebar
/// filter popover until phase 3 replaces their custom chrome with system controls.
/// Do not use in new code.
struct AppToolbarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && isEnabled ? 0.96 : 1)
            .opacity(configuration.isPressed && isEnabled ? 0.86 : 1)
            .animation(AppControlMetrics.stateAnimation, value: configuration.isPressed)
    }
}

struct ToolbarIcon: View {
    let systemName: String
    var size: CGFloat = AppControlMetrics.iconButtonSize

    var body: some View {
        Image(systemName: systemName)
            .symbolRenderingMode(.monochrome)
            .frame(width: size, height: size)
    }
}
