import SwiftUI

struct SSHConfigDetailView: View {
    let entry: SSHConfigEntry?
    let emptyState: AppEmptyStateContent
    let onCopy: (String) -> Void

    var body: some View {
        if let entry {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    InfoCard {
                        DetailTitle(
                            title: entry.host,
                            subtitle: entry.hostName,
                            systemImage: "doc.text.magnifyingglass"
                        )
                    }

                    InfoCard(padding: 16) {
                        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 4) {
                            ForEach(entry.fields) { field in
                                detailField(for: field)
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            AppEmptyStateView(content: emptyState)
        }
    }

    func detailField(for field: SSHConfigField) -> DetailField {
        DetailField(title: field.name, value: field.value, onCopy: onCopy)
    }
}
