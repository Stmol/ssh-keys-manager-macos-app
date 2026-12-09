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
/// directory no longer exists on disk. The path itself is the VoiceOver label
/// (it is the information); the reveal action rides in the accessibility
/// value. A minimum frame grows the hit area to the 28pt desktop default
/// without changing the visible row.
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
                .frame(maxWidth: .infinity, minHeight: AppControlMetrics.controlMinHit, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!canRevealPath)
        .help(helpText)
        .accessibilityValue(helpText)
    }
}

private struct AppSheetSupportingTextModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Pinned sidebar search field (owner decision 2026-12-09, review rounds 2–4),
/// replacing `.searchable` and its trailing toolbar button. Matches the system
/// search field anatomy — leading Search icon, placeholder text, Clear button
/// — in a capsule filled with the opaque system control-surface color
/// (round 4: an opaque semantic fill renders pixel-identical in both areas
/// regardless of the material sampled beneath; a translucent fill could
/// composite differently per area). The icon and placeholder keep the
/// standard secondary/placeholder label colors. Live filtering, system
/// focus ring; hides together with the sidebar when the column collapses.
struct SidebarSearchField: View {
    @Binding var text: String
    let placeholder: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Clear search")
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color(nsColor: .controlBackgroundColor)))
    }
}

extension View {
    func appSheetSupportingText() -> some View {
        modifier(AppSheetSupportingTextModifier())
    }
}
