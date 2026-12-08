import SwiftUI

struct AppShellView: View {
    @Bindable var model: AppModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            Tab(AppTab.keys.title, systemImage: AppTab.keys.systemImage, value: AppTab.keys) {
                SSHKeysView(model: model)
                    .navigationTitle(AppTab.keys.windowTitle)
            }

            Tab(AppTab.config.title, systemImage: AppTab.config.systemImage, value: AppTab.config) {
                SSHConfigView(model: model)
                    .navigationTitle(AppTab.config.windowTitle)
            }
        }
        .focusedSceneValue(\.appReadOnlyMode, $model.isReadOnlyModeEnabled)
        .notificationOverlay($model.notification)
    }
}

/// Status chip shown in a window toolbar while the app runs in read-only mode.
/// It reports state; it is not an action.
struct ReadOnlyModeStatusBadge: View {
    var body: some View {
        Label("Read-only", systemImage: "checkmark.circle.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Read-only mode is enabled")
    }
}
