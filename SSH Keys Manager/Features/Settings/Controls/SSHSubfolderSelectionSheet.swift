import AppKit
import SwiftUI

struct SSHSubfolderSelectionSheet: View {
    let availableFolders: [String]
    let onApply: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String>
    @State private var searchText = ""
    /// Selected folders that no longer exist on disk; kept so they come back if the folder reappears.
    private let missingSelectedFolders: [String]

    init(availableFolders: [String], selectedFolders: [String], onApply: @escaping ([String]) -> Void) {
        self.availableFolders = availableFolders
        self.onApply = onApply
        _selection = State(initialValue: Set(selectedFolders))
        missingSelectedFolders = selectedFolders.filter { !availableFolders.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            DetailTitle(
                title: "Selected Folders",
                subtitle: selectionSummary,
                systemImage: "folder.badge.gearshape"
            )

            HStack(spacing: 8) {
                AppFormCapsule {
                    GridRow {
                        AppFormFieldLabel(title: "Search folders")
                        TextField("Search folders", text: $searchText)
                    }
                }

                AppButton("Select All", action: selectAllFiltered)
                    .disabled(filteredFolders.allSatisfy(selection.contains))
                    .help("Select all folders shown in the list")

                AppButton("Select None", action: deselectAllFiltered)
                    .disabled(!filteredFolders.contains(where: selection.contains))
                    .help("Deselect all folders shown in the list")
            }

            SSHSubfolderSelectionList(
                folders: filteredFolders,
                selection: $selection
            )

            HStack {
                Spacer()

                AppButton("Cancel", action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)

                AppButton("Apply", tone: .primary, action: apply)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    private var filteredFolders: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !query.isEmpty else {
            return availableFolders
        }

        return availableFolders.filter { $0.localizedStandardContains(query) }
    }

    private var selectionSummary: String {
        let selectedCount = availableFolders.filter(selection.contains).count
        return "\(selectedCount) of \(availableFolders.count) selected"
    }

    private func selectAllFiltered() {
        selection.formUnion(filteredFolders)
    }

    private func deselectAllFiltered() {
        selection.subtract(filteredFolders)
    }

    private func apply() {
        let folders = availableFolders.filter(selection.contains) + missingSelectedFolders
        onApply(folders)
        dismiss()
    }
}
