import SwiftUI

struct AppShellView: View {
    @Bindable var model: AppModel

    var body: some View {
        // Keep the split and its toolbar attached while the detail tabs switch.
        // Replacing the whole split interrupts the native tab animation.
        NavigationSplitView(columnVisibility: .constant(.all)) {
            // Keep each list mounted so returning to a tab restores its scroll position.
            ZStack {
                SSHKeysView(model: model)
                    .sidebarActive(model.selectedTab == .keys)
                SSHConfigView(model: model)
                    .sidebarActive(model.selectedTab == .config)
            }
            .navigationSplitViewColumnWidth(
                min: AppModel.sidebarMinColumnWidth,
                ideal: AppModel.sidebarIdealColumnWidth,
                max: AppModel.sidebarMaxColumnWidth
            )
            .toolbar(removing: .sidebarToggle)
            .modifier(SidebarWidthReporter(width: $model.sidebarWidth))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    AppSidebarToolbar(model: model)
                }
            }
        } detail: {
            TabView(selection: $model.selectedTab) {
                Tab(AppTab.keys.title, systemImage: AppTab.keys.systemImage, value: AppTab.keys) {
                    SSHKeysView(model: model).detail
                        .focusedValue(\.detailTab, AppTab.keys)
                }

                Tab(AppTab.config.title, systemImage: AppTab.config.systemImage, value: AppTab.config) {
                    SSHConfigView(model: model).detail
                        .focusedValue(\.detailTab, AppTab.config)
                }
            }
            .notificationOverlay($model.notification)
            .toolbar {
                if model.isReadOnlyModeEnabled {
                    ToolbarItem(placement: .navigation) {
                        ReadOnlyModeStatusBadge(disableReadOnlyMode: disableReadOnlyMode)
                            .padding(.leading, 16)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItem(placement: .primaryAction) {
                    switch model.selectedTab {
                    case .keys:
                        SSHKeysView(model: model).keyActionsMenu
                    case .config:
                        SSHConfigView(model: model).entryActionsMenu
                    }
                }
            }
        }
        .toolbar(removing: .sidebarToggle)
        .navigationTitle(model.selectedTab.windowTitle)
        .sheet(item: $model.activeKeySheet) { sheet in
            KeyAreaSheetContent(sheet: sheet, model: model)
                .environment(\.locale, L10n.locale)
        }
        .sheet(item: $model.activeKeyDetailSheet) { sheet in
            KeyDetailSheetContent(sheet: sheet, model: model)
                .environment(\.locale, L10n.locale)
        }
        .sheet(item: $model.activeConfigSheet) { sheet in
            ConfigSheetContent(sheet: sheet, model: model)
                .environment(\.locale, L10n.locale)
        }
    }

    private func disableReadOnlyMode() {
        model.isReadOnlyModeEnabled = false
        model.notification = AppNotification(
            message: L10n.text("Read-only mode is off"),
            kind: .success,
            fixedDuration: .seconds(1.5)
        )
    }
}

private extension View {
    func sidebarActive(_ active: Bool) -> some View {
        opacity(active ? 1 : 0)
            .accessibilityHidden(!active)
            .allowsHitTesting(active)
            .disabled(!active)
    }
}
