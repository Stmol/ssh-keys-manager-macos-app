import AppKit
import SwiftUI

struct SSHDirectoryPathLabel: View {
    let path: String

    var body: some View {
        Text(path)
            .font(.system(.body, design: .monospaced))
            .textSelection(.enabled)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                .quaternary,
                in: .rect(cornerRadius: AppSectionMetrics.boxCornerRadius, style: .continuous)
            )
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
