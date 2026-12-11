import SwiftUI

struct SSHKeysView: View {
    @Bindable var model: AppModel

    /// Width-responsive toolbar (owner decision 2026-12-09, round 6): the
    /// sidebar is a non-collapsible content column. While it is wide enough
    /// the area actions render as separate buttons [refresh][sort][filter]
    /// with the primary last; when they no longer fit, the secondary actions
    /// collapse into the "..." pull-down and the primary leads. The width is
    /// SHARED with the config area (PR #17 remark 5), so both tabs always
    /// show the same cluster.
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
            SSHKeysSidebar(
                keys: model.displayedKeys,
                sshDirectoryPath: model.sshDirectoryPath,
                isLoading: model.isLoadingKeys,
                errorMessage: model.keyErrorMessage,
                canRevealSSHDirectory: model.canRevealSSHDirectoryInFinder,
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
                rowActions: keyRowActions,
                selectedKeyID: $model.selectedKeyID
            )
            .navigationSplitViewColumnWidth(min: AppModel.sidebarMinColumnWidth, ideal: AppModel.sidebarIdealColumnWidth, max: AppModel.sidebarMaxColumnWidth)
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
                // Wide: [refresh][sort][filter][primary]. Narrow:
                // [...][primary] (owner decision, round 7: the primary is
                // always the rightmost control). The items stay installed in
                // both width modes and only their content swaps (owner round
                // 4), so the mode change during a divider drag never rebuilds
                // the item viewer hierarchy.
                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        Button {
                            model.loadKeys()
                        } label: {
                            Label("Refresh Keys", systemImage: "arrow.clockwise")
                        }
                        .font(.body.weight(.medium))
                        .disabled(model.isLoadingKeys)
                        .help("Refresh SSH keys from the selected directory")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        SortOrderMenu(
                            sortOrder: $model.keySortOrder,
                            help: "Sort SSH keys",
                            accessibilityLabel: "Sort SSH keys"
                        )
                        .font(.body.weight(.medium))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        SSHKeyFilterMenu(
                            selectedList: $model.selectedKeyList,
                            completePairCount: model.keys.count,
                            otherKeyCount: model.otherKeys.count
                        )
                        .font(.body.weight(.medium))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if !showsSeparateActions {
                        Menu {
                            Button {
                                model.loadKeys()
                            } label: {
                                Label("Refresh Keys", systemImage: "arrow.clockwise")
                            }
                            .disabled(model.isLoadingKeys)

                            SortOrderMenu(
                                sortOrder: $model.keySortOrder,
                                help: "Sort SSH keys",
                                accessibilityLabel: "Sort SSH keys",
                                showsIconOnlyLabel: false
                            )

                            SSHKeyFilterMenu(
                                selectedList: $model.selectedKeyList,
                                completePairCount: model.keys.count,
                                otherKeyCount: model.otherKeys.count,
                                showsIconOnlyLabel: false
                            )
                        } label: {
                            Label("More Actions", systemImage: "ellipsis")
                                .labelStyle(.iconOnly)
                        }
                        .menuIndicator(.hidden)
                        .font(.body.weight(.medium))
                        .help("Refresh, sort, and filter SSH keys")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if !showsSeparateActions {
                        generateKeyButton
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    if showsSeparateActions {
                        generateKeyButton
                    }
                }
            }
        } detail: {
            SSHKeyDetailView(
                key: model.selectedKey,
                emptyState: keyDetailEmptyState,
                isReadOnlyModeEnabled: model.isReadOnlyModeEnabled,
                onReveal: {
                    model.revealSelectedKeyInFinder()
                },
                onCopyPublicKey: {
                    await model.copySelectedPublicKey()
                },
                onCopyPrivateKey: {
                    await model.copySelectedPrivateKey()
                },
                onCopyFingerprint: {
                    model.copySelectedFingerprint()
                },
                onRename: { newName in
                    try await model.renameSelectedKey(to: newName)
                },
                onDuplicate: { newName in
                    try await model.duplicateSelectedKey(to: newName)
                },
                onUpdateComment: { comment in
                    try await model.updateSelectedKeyComment(comment)
                },
                onChangePassphrase: { oldPassphrase, newPassphrase in
                    try await model.changeSelectedKeyPassphrase(
                        oldPassphrase: oldPassphrase,
                        newPassphrase: newPassphrase
                    )
                },
                onDelete: {
                    try await model.deleteSelectedKey()
                },
                onPresentSheet: { sheet in
                    model.activeKeyDetailSheet = sheet
                }
            )
        }
        .toolbar(removing: .sidebarToggle)
        .task(id: model.sshDirectoryPath) {
            await model.loadKeysIfNeeded()
        }
    }

    /// Primary action of the keys area, visible at every column width above
    /// the sidebar (owner decision round 6): last in the wide cluster
    /// [refresh][sort][filter][primary], first in the narrow cluster
    /// [primary][...].
    /// One symbol weight (medium) across every toolbar action (round 4).
    private var generateKeyButton: some View {
        Button {
            model.activeKeySheet = .generateKey
        } label: {
            Label("Generate New Key", systemImage: "plus")
        }
        .font(.body.weight(.medium))
        .disabled(model.isLoadingKeys)
        // State-aware help (owner decision, PR #17 review round 7): the
        // button deliberately STAYS enabled in read-only mode — generating
        // creates brand-new files, which read-only allows — so the tooltip
        // states the policy instead of leaving the enabled button reading
        // as an oversight.
        .help(model.isReadOnlyModeEnabled
            ? "Read-only mode blocks changes to existing files. Creating new files stays allowed."
            : "Generate a new private and public SSH key pair")
    }

    /// Context-menu actions for key rows. Sheet-presenting actions select the
    /// row first: the sheets present the model's selected key. Generating and
    /// duplicating stay available in read-only mode; renaming and deleting
    /// mutate existing files and disable in read-only mode.
    private var keyRowActions: SSHKeyRowActions {
        SSHKeyRowActions(
            canMutateExistingFiles: !model.isReadOnlyModeEnabled,
            copyPublicKey: { key in
                Task {
                    await model.copyPublicKey(for: key)
                }
            },
            copyPrivateKey: { key in
                Task {
                    await model.copyPrivateKey(for: key)
                }
            },
            copyFingerprint: { key in
                model.copyFingerprint(for: key)
            },
            rename: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .rename(key)
            },
            duplicate: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .duplicate(key)
            },
            reveal: { key in
                model.revealKeyInFinder(key)
            },
            delete: { key in
                model.selectedKeyID = key.id
                model.activeKeyDetailSheet = .delete(key)
            }
        )
    }

    private var keyDetailEmptyState: AppEmptyStateContent {
        if model.isLoadingKeys {
            return AppEmptyStateContent(
                title: "Loading SSH Keys",
                message: "Please wait while the app reads the selected SSH workspace.",
                systemImage: "arrow.clockwise"
            )
        }

        if let errorMessage = model.keyErrorMessage {
            return AppEmptyStateContent(
                title: "SSH Keys Unavailable",
                message: errorMessage,
                systemImage: "exclamationmark.triangle"
            )
        }

        return AppEmptyStateContent(
            title: "Select a Key",
            message: "Choose a key in the sidebar to display its details.",
            systemImage: "key"
        )
    }
}
