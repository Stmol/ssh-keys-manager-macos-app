import SwiftUI

struct SSHKeysView: View {
    @Bindable var model: AppModel

    var body: some View {
        SSHKeysSidebar(
            keys: model.displayedKeys,
            sshDirectoryPath: model.sshDirectoryPath,
            isLoading: model.isLoadingKeys,
            errorMessage: model.keyErrorMessage,
            canRevealSSHDirectory: model.isSSHDirectoryRevealable,
            onRevealDirectory: {
                model.revealSSHDirectoryInFinder()
            },
            emptyStateContent: SSHKeysSidebarEmptyState.content(
                totalKeyCount: model.keys.count + model.otherKeys.count,
                onGenerateKey: {
                    model.activeKeySheet = .generateKey
                }
            ),
            searchText: $model.searchText,
            rowActions: SSHKeyActions(model: model),
            selectedKeyID: $model.selectedKeyID
        )
    }

    var detail: some View {
        SSHKeyDetailView(
            key: model.selectedKey,
            emptyState: keyDetailEmptyState,
            actions: SSHKeyActions(model: model)
        )
        .task(id: model.sshDirectoryPath) {
            await model.loadKeysIfNeeded()
        }
    }

    var keyActionsMenu: some View {
        let key = model.selectedKey
        return Menu {
            if let key {
                SSHKeyMenuItems(key: key, actions: SSHKeyActions(model: model))
            }
        } label: {
            Label("Key Actions", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .help("Actions for the selected key")
        .disabled(key == nil || model.hasActiveSheet)
    }

    private var keyDetailEmptyState: AppEmptyStateContent {
        if model.isLoadingKeys {
            return AppEmptyStateContent(
                title: L10n.text("Loading SSH Keys"),
                message: L10n.text("Please wait while the app reads the selected SSH workspace."),
                systemImage: "arrow.clockwise"
            )
        }

        if let errorMessage = model.keyErrorMessage {
            return AppEmptyStateContent(
                title: L10n.text("SSH Keys Unavailable"),
                message: errorMessage,
                systemImage: "exclamationmark.triangle"
            )
        }

        return AppEmptyStateContent(
            title: L10n.text("Select a Key"),
            message: L10n.text("Choose a key in the sidebar to display its details."),
            systemImage: "key"
        )
    }
}

extension AppSidebarToolbar {
    var keysActions: some View {
        SidebarToolbarActions(
            width: $model.sidebarWidth,
            overflowHelp: L10n.text("Refresh, sort, and filter SSH keys"),
            primary: generateKeyButton
        ) { isWide in
            ToolbarRefreshButton(
                title: L10n.text("Refresh Keys"),
                help: L10n.text("Refresh SSH keys from the selected directory"),
                isDisabled: model.isLoadingKeys
            ) {
                model.loadKeys()
            }

            SortOrderMenu(
                sortOrder: $model.keySortOrder,
                help: L10n.text("Sort SSH keys"),
                accessibilityLabel: L10n.text("Sort SSH keys"),
                showsIconOnlyLabel: isWide
            )

            SSHKeyFilterMenu(
                selectedList: $model.selectedKeyList,
                completePairCount: model.keys.count,
                otherKeyCount: model.otherKeys.count,
                showsIconOnlyLabel: isWide
            )
        }
    }

    private var generateKeyButton: some View {
        Button("Generate New Key", systemImage: "plus") {
            model.activeKeySheet = .generateKey
        }
        .accessibilityLabel("Generate New Key")
        .font(.body.weight(.medium))
        .disabled(model.isLoadingKeys)
        // State-aware help (owner decision, PR #17 review round 7): the
        // button deliberately STAYS enabled in read-only mode — generating
        // creates brand-new files, which read-only allows — so the tooltip
        // states the policy instead of leaving the enabled button reading
        // as an oversight.
        .help(model.isReadOnlyModeEnabled
            ? L10n.text("Read-only mode blocks changes to existing files. Creating new files stays allowed.")
            : L10n.text("Generate a new private and public SSH key pair"))
    }
}
