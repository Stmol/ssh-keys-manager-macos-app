import SwiftUI

struct SSHConfigView: View {
    @Bindable var model: AppModel

    /// Shared sidebar visibility (owner decision 2026-12-09, round 3): one
    /// model-owned source of truth drives both area split views, so the
    /// sidebar collapses and restores in sync across tabs.
    private var sidebarVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { model.isSidebarShown ? .all : .detailOnly },
            set: { model.isSidebarShown = $0 != .detailOnly }
        )
    }

    var body: some View {
        NavigationSplitView(columnVisibility: sidebarVisibility) {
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
                searchText: $model.configSearchText,
                rowActions: configRowActions,
                selectedEntryID: $model.selectedConfigEntryID
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 320, max: 480)
            .toolbar {
                // Unified order across both areas (owner decision round 3):
                // [refresh] [sort] [area-specific: reachability] [add/primary].
                // The items stay installed in both collapse states and only
                // their content empties (owner round 4). The emptiness
                // follows the DEFERRED toolbar-content phase so AppKit never
                // rebuilds the section's item viewers inside the column
                // animation (owner round 5, hunt findings).
                ToolbarItem(placement: .primaryAction) {
                    if model.isSidebarToolbarContentShown {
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
                    if model.isSidebarToolbarContentShown {
                        SortOrderMenu(
                            sortOrder: $model.configSortOrder,
                            help: "Sort SSH config hosts",
                            accessibilityLabel: "Sort SSH config hosts"
                        )
                        .font(.body.weight(.medium))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if model.isSidebarToolbarContentShown {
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
                    if model.isSidebarToolbarContentShown {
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
        .toolbar {
            // The primary action survives collapsing (owner round 2). Its
            // visibility follows the same deferred phase as the sidebar-
            // column items, so it stays on screen through the column
            // animation instead of swapping at the press (owner round 5).
            ToolbarItem(placement: .navigation) {
                if !model.isSidebarToolbarContentShown {
                    addHostEntryButton
                }
            }
        }
        .task(id: model.sshDirectoryPath) {
            await model.loadConfigIfNeeded()
        }
    }

    /// Primary action of the config area. Attached to the sidebar column while
    /// it is shown (leading cluster above the list); attached to the split
    /// view at the leading edge when the sidebar is collapsed, so it is the
    /// one action that survives collapsing (owner decision 2026-12-09).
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
