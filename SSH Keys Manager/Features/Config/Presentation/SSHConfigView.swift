import SwiftUI

struct SSHConfigView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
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
                rowActions: configRowActions,
                selectedEntryID: $model.selectedConfigEntryID
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 320, max: 480)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    SortOrderMenu(
                        sortOrder: $model.configSortOrder,
                        help: "Sort SSH config hosts",
                        accessibilityLabel: "Sort SSH config hosts"
                    )
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.loadConfig()
                    } label: {
                        Label("Refresh Config", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isLoadingConfig)
                    .help("Refresh SSH config from disk")
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.checkConfigHostReachability()
                    } label: {
                        Label(
                            "Check SSH host reachability",
                            systemImage: "dot.radiowaves.left.and.right"
                        )
                    }
                    .disabled(model.isCheckingConfigHosts)
                    .help(
                        model.isCheckingConfigHosts
                            ? "Checking SSH host reachability"
                            : "Check SSH host reachability"
                    )
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.activeConfigSheet = .add
                    } label: {
                        Label("Add Host Entry", systemImage: "plus")
                    }
                    .disabled(model.isConfigFileMissing || model.isReadOnlyModeEnabled)
                    .help(addHostHelp)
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
        .searchable(
            text: $model.configSearchText,
            placement: .toolbar,
            prompt: "Search hosts"
        )
        .task(id: model.sshDirectoryPath) {
            await model.loadConfigIfNeeded()
        }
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
