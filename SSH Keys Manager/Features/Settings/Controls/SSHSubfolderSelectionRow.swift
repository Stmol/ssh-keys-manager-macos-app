import SwiftUI
struct SSHSubfolderSelectionRow: View {
    @Bindable var model: AppModel
    @State private var isSelectionSheetPresented = false

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            SettingsRowLabel(title: L10n.text("Selected Folders"), description: summary)
            Spacer(minLength: 0)

            AppButton(L10n.text("Choose..."), systemImage: "checklist") {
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
            .environment(\.locale, L10n.locale)
        }
    }

    private var summary: String {
        let availableCount = model.availableSubfolders.count

        guard availableCount > 0 else {
            return L10n.text("No subfolders found in the SSH keys directory.")
        }

        let selectedCount = model.availableSubfolders.filter(model.selectedSubfolders.contains).count
        return L10n.text("\(selectedCount) of \(availableCount) selected")
    }
}
