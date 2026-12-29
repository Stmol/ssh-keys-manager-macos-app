import SwiftUI

struct CopyableDetailValue: View {
    let title: String
    let value: String?
    let onCopy: () -> Void

    @State private var isHovered = false

    private var showsHover: Bool { isHovered && value != nil }

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(showsHover ? 1 : 0)
                    .accessibilityHidden(true)

                Text(value ?? "Unavailable")
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(AppColors.hoverFill.opacity(showsHover ? 1 : 0), in: Capsule())
            .frame(minHeight: AppControlMetrics.controlMinHit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The trailing edge of the capsule uses the card inset, leaving the full text column available.
        .padding(.trailing, -AppControlMetrics.pillHorizontalPadding)
        .disabled(value == nil)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(value.map { "Copy \(title) to clipboard\n\($0)" } ?? "Unavailable")
        .accessibilityLabel("Copy \(title)")
        .accessibilityValue(value ?? "Unavailable")
    }
}
