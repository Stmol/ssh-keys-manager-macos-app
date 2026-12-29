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
                }

                Tab(AppTab.config.title, systemImage: AppTab.config.systemImage, value: AppTab.config) {
                    SSHConfigView(model: model).detail
                }
            }
            .toolbar {
                if model.selectedTab == .keys {
                    ToolbarItem(placement: .primaryAction) {
                        SSHKeysView(model: model).keyActionsMenu
                    }
                }
                if model.isReadOnlyModeEnabled {
                    ToolbarItem(placement: .primaryAction) {
                        ReadOnlyModeStatusBadge()
                            // The shell-level trailing slot ends ~4pt from the
                            // window edge; every content pane in the app keeps a
                            // 20pt margin from the window edge (the detail card's
                            // `.padding(20)` line), so the badge pads the
                            // remaining distance to sit on that same line
                            // (owner decision, PR #17 review round 5).
                            .padding(.trailing, 16)
                    }
                    // The system frames every toolbar item with the shared
                    // Liquid Glass capsule (the same pill as the tab bar). The
                    // owner rejects that for this badge (PR #17 review round 4):
                    // it is a flat status chip, so the item opts out of the
                    // shared background and the badge draws its own thin
                    // capsule instead.
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .toolbar(removing: .sidebarToggle)
        .navigationTitle(model.selectedTab.windowTitle)
        .notificationOverlay($model.notification)
        .sheet(item: $model.activeKeySheet) { sheet in
            KeyAreaSheetContent(sheet: sheet, model: model)
        }
        .sheet(item: $model.activeKeyDetailSheet) { sheet in
            KeyDetailSheetContent(sheet: sheet, model: model)
        }
        .sheet(item: $model.activeConfigSheet) { sheet in
            ConfigSheetContent(sheet: sheet, model: model)
        }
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
