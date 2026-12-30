import SwiftUI

struct SSHConfigEntryList: View {
    let entries: [SSHConfigEntry]
    let listFocus: FocusState<Bool>.Binding
    let isLoading: Bool
    let errorMessage: String?
    /// Rendered in place of the list when nothing is displayed (HIG M2):
    /// the area view selects between the no-hosts call to action and the
    /// filtered-empty hint.
    let emptyStateContent: AppEmptyStateContent
    let hostStatuses: [SSHConfigEntry.ID: SSHConfigHostReachabilityStatus]
    let rowActions: SSHConfigRowActions
    @Binding var selectedEntryID: SSHConfigEntry.ID?

    var body: some View {
        Group {
            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.small)

                    Text("Loading SSH config...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                AppEmptyStateView(
                    content: AppEmptyStateContent(
                        title: L10n.text("Unable to Load Config"),
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle"
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if entries.isEmpty {
                AppSidebarEmptyStateView(content: emptyStateContent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $selectedEntryID) {
                    ForEach(entries) { entry in
                        SSHConfigRow(
                            entry: entry,
                            status: hostStatuses[entry.id],
                            isSelected: entry.id == selectedEntryID
                        )
                            .tag(entry.id)
                            .contextMenu {
                                contextMenu(for: entry)
                            }
                    }
                }
                .listStyle(.sidebar)
                .focused(listFocus)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Mirrors the toolbar's Edit Entry / Delete Entry actions. Both
    /// mutate the existing config file and disable in read-only mode.
    @ViewBuilder
    private func contextMenu(for entry: SSHConfigEntry) -> some View {
        Button("Edit…") {
            rowActions.edit(entry)
        }
        .disabled(!rowActions.canMutateExistingFiles)

        Divider()

        Button("Delete…", role: .destructive) {
            rowActions.delete(entry)
        }
        .disabled(!rowActions.canMutateExistingFiles)
    }
}
