import AppKit
import SwiftUI

struct SSHSubfolderSelectionList: View {
    let folders: [String]
    @Binding var selection: Set<String>

    var body: some View {
        Group {
            if folders.isEmpty {
                Text("No folders match your search.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(folders, id: \.self) { folder in
                            SSHSubfolderToggleRow(
                                folder: folder,
                                isOn: Binding(
                                    get: { selection.contains(folder) },
                                    set: { isOn in
                                        if isOn {
                                            selection.insert(folder)
                                        } else {
                                            selection.remove(folder)
                                        }
                                    }
                                )
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
            }
        }
        .frame(height: 280)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        }
    }
}
