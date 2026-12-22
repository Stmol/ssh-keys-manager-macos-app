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
///
/// Hover affordance (sidebar refresh): while the pointer is over the label,
/// a light quaternary pill fades in behind it and a small `arrow.up.right`
/// symbol appears before the path — the first-party cue that the label is
/// clickable. The click routes to the SAME shared reveal action it always
/// did (`AppModel.revealSSHDirectoryInFinder` / `revealConfigInFinder`);
/// only the affordance is new. The arrow slot and the pill padding are
/// ALWAYS in the layout — hover toggles opacity only — so hovering never
/// shifts the header row's layout. The label renders through the shared
/// SidebarSubtitleStyle token (owner revision 2: exactly the row subtitle
/// font), and the pill geometry comes from the shared AppControlMetrics
/// pill paddings with the same Capsule treatment as the row identity
/// chips (owner revision 3).
struct RevealPathButton: View {
    let path: String
    let canRevealPath: Bool
    let helpText: String
    let action: () -> Void

    @State private var isHovered = false

    private var showsHoverAffordance: Bool {
        isHovered && canRevealPath
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(showsHoverAffordance ? 1 : 0)
                    .accessibilityHidden(true)
                Text(path)
                    .sidebarSubtitleStyle()
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(
                AppColors.hoverFill.opacity(showsHoverAffordance ? 1 : 0),
                in: Capsule()
            )
            .frame(minHeight: AppControlMetrics.controlMinHit, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        // Borderless buttons dim their label (measured: secondary caption
        // rendered #BFBFBF inside the button vs the exact #808080 token
        // color outside it). The button-level foreground re-asserts the
        // token's exact color so the path label matches the row subtitles
        // pixel-for-pixel (owner revision 2: same style token, not a
        // lookalike).
        .foregroundStyle(.secondary)
        .disabled(!canRevealPath)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(.easeInOut(duration: 0.12), value: showsHoverAffordance)
        .help(helpText)
        .accessibilityValue(helpText)
    }
}
