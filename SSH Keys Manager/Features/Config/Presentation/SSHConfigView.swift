import SwiftUI

struct SSHConfigView: View {
    @Bindable var model: AppModel

    /// Width-responsive toolbar (owner decision 2026-12-09, round 6): the
    /// sidebar is a non-collapsible content column. While it is wide enough
    /// the area actions render as separate buttons [refresh][sort][ping]
    /// with the primary last; when they no longer fit, the secondary actions
    /// collapse into the "..." pull-down and the primary leads.
    /// The width is SHARED with the keys area (PR #17 remark 5), so both
    /// tabs always show the same cluster.
    private var showsSeparateActions: Bool {
        AppModel.isSidebarToolbarWide(model.sidebarWidth)
    }

    /// Enforced full visibility (owner decision round 6): the binding ignores
    /// every write, so even a programmatic collapse request cannot change it.
    private var enforcedVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(get: { .all }, set: { _ in })
    }

    var body: some View {
        NavigationSplitView(columnVisibility: enforcedVisibility) {
            SSHConfigSidebar(
                entries: model.displayedConfigEntries,
                sshDirectoryPath: model.sshDirectoryPath,
                isLoading: model.isLoadingConfig,
                errorMessage: model.configErrorMessage,
                canRevealSSHDirectory: model.canRevealSSHDirectoryInFinder,
                onRevealConfig: {
                    model.revealConfigInFinder()
                },
                hostStatuses: model.configHostStatuses,
                emptyStateContent: SSHConfigSidebarEmptyState.content(
                    isConfigFileMissing: model.isConfigFileMissing,
                    totalHostCount: model.configEntries.count,
                    canAddHost: !model.isConfigFileMissing && !model.isReadOnlyModeEnabled,
                    onAddHost: {
                        model.activeConfigSheet = .add
                    }
                ),
                searchText: $model.configSearchText,
                rowActions: configRowActions,
                selectedEntryID: $model.selectedConfigEntryID
            )
            .navigationSplitViewColumnWidth(min: AppModel.sidebarMinColumnWidth, ideal: AppModel.sidebarIdealColumnWidth, max: AppModel.sidebarMaxColumnWidth)
            // Content column, not a navigation sidebar (owner decision
            // round 6): no collapse path exists. The default sidebar toggle
            // is removed; the divider only resizes within [min, max].
            .toolbar(removing: .sidebarToggle)
            .background(
                GeometryReader { geo in
                    // A background reader, not onGeometryChange on the
                    // sidebar content: the latter stops divider dragging
                    // (measured on this bridge). No initial onAppear write:
                    // when this tab's split tree re-attaches it lays out at
                    // its stale width first, and writing that into the
                    // shared model would erase the other tab's width
                    // (PR #17 remark 5). The SidebarCollapseGuard syncs the
                    // tree to the shared width instead; every later width
                    // change (drag or heal) flows through onChange.
                    Color.clear
                        .onChange(of: geo.size.width) { _, newValue in
                            model.sidebarWidth = newValue
                        }
                }
            )
            .toolbar {
                // Wide: [refresh][sort][reachability][primary]. Narrow:
                // [...][primary] (owner decision, round 7: the primary is
                // always the rightmost control). The items stay installed in
                // both width modes and only their content swaps (owner round
                // 4), so the mode change during a divider drag never rebuilds
                // the item viewer hierarchy.
                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        Button {
                            model.loadConfig()
                        } label: {
                            Label("Refresh Config", systemImage: "arrow.clockwise")
                        }
                        .font(.body.weight(.medium))
                        .disabled(model.isLoadingConfig)
                        .help("Refresh SSH config from disk")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        SortOrderMenu(
                            sortOrder: $model.configSortOrder,
                            help: "Sort SSH config hosts",
                            accessibilityLabel: "Sort SSH config hosts"
                        )
                        .font(.body.weight(.medium))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        Button {
                            model.checkConfigHostReachability()
                        } label: {
                            Label(
                                "Check SSH host reachability",
                                systemImage: "dot.radiowaves.left.and.right"
                            )
                        }
                        .font(.body.weight(.medium))
                        .disabled(model.isCheckingConfigHosts)
                        .help(
                            model.isCheckingConfigHosts
                                ? "Checking SSH host reachability"
                                : "Check SSH host reachability"
                        )
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if !showsSeparateActions {
                        Menu {
                            Button {
                                model.loadConfig()
                            } label: {
                                Label("Refresh Config", systemImage: "arrow.clockwise")
                            }
                            .disabled(model.isLoadingConfig)

                            SortOrderMenu(
                                sortOrder: $model.configSortOrder,
                                help: "Sort SSH config hosts",
                                accessibilityLabel: "Sort SSH config hosts",
                                showsIconOnlyLabel: false
                            )

                            Button {
                                model.checkConfigHostReachability()
                            } label: {
                                Label(
                                    "Check SSH host reachability",
                                    systemImage: "dot.radiowaves.left.and.right"
                                )
                            }
                            .disabled(model.isCheckingConfigHosts)
                        } label: {
                            Label("More Actions", systemImage: "ellipsis")
                                .labelStyle(.iconOnly)
                        }
                        .menuIndicator(.hidden)
                        .font(.body.weight(.medium))
                        .help("Refresh, sort, and check SSH host reachability")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if !showsSeparateActions {
                        addHostEntryButton
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        addHostEntryButton
                    }
                }
            }
        } detail: {
            SSHConfigDetailView(
                entry: model.selectedConfigEntry,
                emptyState: configDetailEmptyState,
                isReadOnlyModeEnabled: model.isReadOnlyModeEnabled,
                onEdit: { entry in
                    model.activeConfigSheet = .edit(entry)
                },
                onDelete: { entry in
                    model.activeConfigSheet = .delete(entry)
                }
            )
        }
        .toolbar(removing: .sidebarToggle)
        .task(id: model.sshDirectoryPath) {
            await model.loadConfigIfNeeded()
        }
    }

    /// Primary action of the config area, visible at every column width
    /// above the sidebar (owner decision round 6): last in the wide cluster
    /// [refresh][sort][reachability][primary], first in the narrow cluster
    /// [primary][...].
    /// Stays disabled — never hidden — in read-only mode.
    /// One symbol weight (medium) across every toolbar action (round 4).
    private var addHostEntryButton: some View {
        Button {
            model.activeConfigSheet = .add
        } label: {
            Label("Add Host Entry", systemImage: "plus")
        }
        .font(.body.weight(.medium))
        .disabled(model.isConfigFileMissing || model.isReadOnlyModeEnabled)
        .help(addHostHelp)
    }

    private var addHostHelp: String {
        if model.isReadOnlyModeEnabled {
            return "Unavailable in read-only mode"
        }

        if model.isConfigFileMissing {
            return "No SSH config file was found in the selected directory."
        }

        return "Append a Host block to SSH config"
    }

    /// Context-menu actions for config rows. Both edit and delete mutate the
    /// existing config file and disable in read-only mode; the sheets select
    /// the clicked row first because they present the model's selection.
    private var configRowActions: SSHConfigRowActions {
        SSHConfigRowActions(
            canMutateExistingFiles: !model.isReadOnlyModeEnabled,
            edit: { entry in
                model.selectedConfigEntryID = entry.id
                model.activeConfigSheet = .edit(entry)
            },
            delete: { entry in
                model.selectedConfigEntryID = entry.id
                model.activeConfigSheet = .delete(entry)
            }
        )
    }

    private var configDetailEmptyState: AppEmptyStateContent {
        let configPath = SSHWorkspacePath.configDisplayPath(for: model.sshDirectoryPath)

        if model.isLoadingConfig {
            return AppEmptyStateContent(
                title: "Loading SSH Config",
                message: "Please wait while the app reads \(configPath).",
                systemImage: "arrow.clockwise"
            )
        }

        if let errorMessage = model.configErrorMessage {
            return AppEmptyStateContent(
                title: "SSH Config Unavailable",
                message: errorMessage,
                systemImage: "exclamationmark.triangle"
            )
        }

        if model.isConfigFileMissing {
            return AppEmptyStateContent(
                title: "Config File Missing",
                message: "No SSH config file was found at \(configPath).",
                systemImage: "doc.badge.plus",
                primaryAction: AppEmptyStateAction(
                    title: "Create Config",
                    systemImage: "plus.circle.fill",
                    action: {
                        Task {
                            await model.createEmptyConfigFile()
                        }
                    }
                )
            )
        }

        if model.configEntries.isEmpty {
            return AppEmptyStateContent(
                title: "Config File Is Empty",
                message: "No Host blocks were found in \(configPath). Press Add Host Entry to add the first host.",
                systemImage: "doc.text.magnifyingglass"
            )
        }

        return AppEmptyStateContent(
            title: "Select a Host",
            message: "Choose a host entry to inspect its SSH config fields.",
            systemImage: "server.rack"
        )
    }
}
