import SwiftUI

struct SectionHeader: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title3.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Reveals the workspace path in Finder when clicked. A real borderless button:
/// keyboard-focusable in Full Keyboard Access, disabled (not hidden) when the
/// directory no longer exists on disk.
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!canRevealPath)
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

private struct AppSheetSupportingTextModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    func appSheetSupportingText() -> some View {
        modifier(AppSheetSupportingTextModifier())
    }
}
