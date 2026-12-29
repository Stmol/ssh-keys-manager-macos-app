import SwiftUI

struct DetailField: View {
    let title: String
    let value: String?
    let onCopy: (String) -> Void

    var body: some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 4)
                .help(title)

            CopyableDetailValue(title: title, value: value, onCopy: copyValue)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .contextMenu {
            if value != nil {
                Button("Copy \(title)", action: copyValue)
            }
        }
    }

    func copyValue() {
        guard let value else { return }
        onCopy(value)
    }
}
