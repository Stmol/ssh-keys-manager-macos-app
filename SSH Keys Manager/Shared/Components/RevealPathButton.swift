import SwiftUI

/// Reveals the workspace path in Finder when clicked. A real borderless button:
/// keyboard-focusable in Full Keyboard Access, disabled (not hidden) when the
/// directory no longer exists on disk. The path itself is the VoiceOver label
/// (it is the information); the reveal action rides in the accessibility
/// value. A minimum frame grows the hit area to the 28pt desktop default
/// without changing the visible row. In the sidebar header row (PR #17
/// remark 1) the button hugs its content — the row's Spacer separates it from
/// the count title — and a long path truncates from the middle instead of
/// stretching the button across the row.
struct RevealPathButton: View {
    let path: String
    let canRevealPath: Bool
    let helpText: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(path)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minHeight: AppControlMetrics.controlMinHit, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!canRevealPath)
        .help(helpText)
        .accessibilityValue(helpText)
    }
}
