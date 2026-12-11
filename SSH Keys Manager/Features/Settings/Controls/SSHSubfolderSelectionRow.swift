import SwiftUI
struct SSHSubfolderSelectionRow: View {
    @Bindable var model: AppModel
    @State private var isSelectionSheetPresented = false

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            SettingsRowLabel(title: "Selected Folders", description: summary)
            Spacer(minLength: 0)

            AppButton("Choose...", systemImage: "checklist") {
                isSelectionSheetPresented = true
            }
            .disabled(model.availableSubfolders.isEmpty)
            .help("Choose which subfolders to include")
        }
        .sheet(isPresented: $isSelectionSheetPresented) {
            SSHSubfolderSelectionSheet(
                availableFolders: model.availableSubfolders,
                selectedFolders: model.selectedSubfolders,
                onApply: model.setSelectedSubfolders
            )
        }
    }

    private var summary: String {
        let availableCount = model.availableSubfolders.count

        guard availableCount > 0 else {
            return "No subfolders found in the SSH keys directory."
        }

        let selectedCount = model.availableSubfolders.filter(model.selectedSubfolders.contains).count
        let noun = selectedCount == 1 ? "folder" : "folders"
        return "\(selectedCount) of \(availableCount) \(noun) selected."
    }
}
