import SwiftUI

/// Sidebar-specific components shared by the Keys and Config sidebars: the
/// footer path-reveal button and the pinned search field. Split out of
/// SectionHeader.swift (phase 6 backlog) so each file hosts one concern.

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
                .accessibilityLabel(placeholder)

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
