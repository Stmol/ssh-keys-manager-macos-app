import AppKit
import SwiftUI

extension FocusedValues {
    @Entry var detailFieldValue: String?
    @Entry var detailTab: AppTab?
}

struct CopyableDetailValue: View {
    let title: String
    let value: String?
    let onCopy: () -> Void

    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    private var showsCopyAffordance: Bool { (isHovered || isFocused) && value != nil }

    var body: some View {
        focusableButton
            .focused($isFocused)
            .focusedValue(\.detailFieldValue, value)
            // The trailing edge of the capsule uses the card inset, leaving the full text column available.
            .padding(.trailing, -AppControlMetrics.pillHorizontalPadding)
            .disabled(value == nil)
            .onHover { hovering in
                isHovered = hovering
            }
            .help(value.map { L10n.text("Copy \(title) to clipboard\n\($0)") } ?? L10n.text("Unavailable"))
            .accessibilityLabel("Copy \(title)")
            .accessibilityValue(value ?? L10n.text("Unavailable"))
    }

    @ViewBuilder private var focusableButton: some View {
        // With keyboard navigation enabled, Button already owns Tab and Space.
        if NSApplication.shared.isFullKeyboardAccessEnabled {
            copyButton
        } else {
            copyButton
                .focusable(value != nil, interactions: [.activate, .edit])
                .onKeyPress(.space, phases: .down) { press in
                    guard press.modifiers.isEmpty, value != nil else { return .ignored }
                    onCopy()
                    return .handled
                }
        }
    }

    private var copyButton: some View {
        Button {
            if !NSApplication.shared.isFullKeyboardAccessEnabled {
                // The edit focus target can receive focus after the click action.
                Task { @MainActor in
                    await Task.yield()
                    isFocused = false
                }
            }
            onCopy()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(showsCopyAffordance ? 1 : 0)
                    .accessibilityHidden(true)

                Text(value ?? L10n.text("Unavailable"))
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(AppColors.hoverFill.opacity(showsCopyAffordance ? 1 : 0), in: Capsule())
            .frame(minHeight: AppControlMetrics.controlMinHit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
