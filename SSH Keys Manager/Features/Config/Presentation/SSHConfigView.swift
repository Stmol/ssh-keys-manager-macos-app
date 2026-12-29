import SwiftUI

struct SSHConfigView: View {
    @Bindable var model: AppModel

    var body: some View {
        SSHConfigSidebar(
            entries: model.displayedConfigEntries,
            sshDirectoryPath: model.sshDirectoryPath,
            isLoading: model.isLoadingConfig,
            errorMessage: model.configErrorMessage,
            canRevealSSHDirectory: model.isSSHDirectoryRevealable,
            isConfigFileMissing: model.isConfigFileMissing,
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
    }

    var detail: some View {
        SSHConfigDetailView(
            entry: model.selectedConfigEntry,
            emptyState: configDetailEmptyState,
            onCopy: model.copyDetailValue
        )
        .task(id: model.sshDirectoryPath) {
            await model.loadConfigIfNeeded()
        }
    }

    var entryActionsMenu: some View {
        let entry = model.selectedConfigEntry
        let actions = configRowActions
        return Menu {
            if let entry {
                Button("Edit Entry…", systemImage: "pencil") {
                    actions.edit(entry)
                }
                .disabled(!actions.canMutateExistingFiles)

                Divider()

                Button("Delete Entry…", systemImage: "trash", role: .destructive) {
                    actions.delete(entry)
                }
                .disabled(!actions.canMutateExistingFiles)
            }
        } label: {
            Label("Config Entry Actions", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .help(actions.canMutateExistingFiles ? "Actions for the selected entry" : "Unavailable in read-only mode")
        .disabled(entry == nil || model.hasActiveSheet)
    }

    /// Shared by the toolbar and the row context menu. Both edit and delete mutate the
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

extension AppSidebarToolbar {
    var configActions: some View {
        SidebarToolbarActions(
            width: $model.sidebarWidth,
            overflowHelp: "Refresh, sort, and check SSH host reachability",
            primary: addHostEntryButton
        ) { isWide in
            ToolbarRefreshButton(
                title: "Refresh Config",
                help: "Refresh SSH config from disk",
                isDisabled: model.isLoadingConfig
            ) {
                model.loadConfig()
            }

            SortOrderMenu(
                sortOrder: $model.configSortOrder,
                help: "Sort SSH config hosts",
                accessibilityLabel: "Sort SSH config hosts",
                showsIconOnlyLabel: isWide
            )

            Button(
                "Check SSH host reachability",
                systemImage: "dot.radiowaves.left.and.right"
            ) {
                model.checkConfigHostReachability()
            }
            .accessibilityLabel("Check SSH host reachability")
            .disabled(model.isCheckingConfigHosts)
            .help(
                model.isCheckingConfigHosts
                    ? "Checking SSH host reachability"
                    : "Check SSH host reachability"
            )
        }
    }

    private var addHostEntryButton: some View {
        Button("Add Host Entry", systemImage: "plus") {
            model.activeConfigSheet = .add
        }
        .accessibilityLabel("Add Host Entry")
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
}
