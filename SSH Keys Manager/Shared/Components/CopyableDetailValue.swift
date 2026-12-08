import AppKit
import SwiftUI

struct CopyableDetailValue: View {
    static let rowHeight: CGFloat = 24

    let value: String
    let helpText: String

    private let onCopy: (() -> Void)?

    init(
        value: String,
        helpText: String = "Copy value to clipboard",
        onCopy: (() -> Void)? = nil
    ) {
        self.value = value
        self.helpText = helpText
        self.onCopy = onCopy
    }

    var body: some View {
        Button(action: copy) {
            HStack(spacing: 8) {
                Text(value)
                    .textSelection(.enabled)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.leading)

                Image(systemName: "doc.on.doc")
                    .foregroundStyle(.secondary)
            }
            .frame(height: Self.rowHeight)
        }
        .buttonStyle(.borderless)
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    private func copy() {
        if let onCopy {
            onCopy()
            return
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}
