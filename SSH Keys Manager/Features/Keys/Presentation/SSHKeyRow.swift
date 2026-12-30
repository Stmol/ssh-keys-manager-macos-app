import SwiftUI

/// Sidebar row content: icon, headline, comment, type badge. The sidebar
/// `List` paints selection and hover; this view draws no row chrome. The
/// type badge is identity: it never shrinks or truncates — the row adapts
/// like responsive web layout (owner decision, PR #17 review round 3,
/// applied here in the same fixed-size overflow class as the config user
/// badge): while the full row fits, everything renders; once the column
/// is too narrow for the intrinsic badge, the badge hides and the key
/// name keeps the whole width. No row can overflow the sidebar's right
/// edge.
struct SSHKeyRow: View {
    let key: SSHKeyItem
    /// Driven by the list's single selection binding: click, arrow-key,
    /// and search-filtered selection all flow through it (one behavior,
    /// one path). Classic macOS sidebar treatment (sidebars.md › Best
    /// practices: sidebar icons use the accent color): the icon follows
    /// the accent color, the title is regular weight, and ONLY the
    /// selected row's label is emphasized. The selected row's icon
    /// color (primary when focused, accent when unfocused) comes from
    /// the shared SidebarRowIconTint — see that type for the measured
    /// rationale (owner decision on the sidebar refresh round,
    /// rejecting white: the macOS 26/27 sidebar selection fill is light
    /// glass — #D7D7D8 sampled in light mode — so a white icon measured
    /// ~1.4:1 and was illegible; Mail renders its selected sidebar icon
    /// in the label color too).
    let isSelected: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rowContent(showsBadge: true)
            rowContent(showsBadge: false)
        }
    }

    private func rowContent(showsBadge: Bool) -> some View {
        HStack(spacing: AppControlMetrics.rowIconTitleSpacing) {
            KeyRowIcon(isPassphraseProtected: key.isPassphraseProtected, isSelected: isSelected)
            // Flexible with a small ideal (see SSHConfigRow): the text
            // claims all leftover width, and the 60pt ideal is the
            // guaranteed minimum the title keeps before the badge variant
            // is abandoned.
            KeyRowText(key: key, isSelected: isSelected)
                .frame(idealWidth: 60, maxWidth: .infinity, alignment: .leading)
            if showsBadge {
                KeyTypeBadge(type: key.displayType)
            }
        }
    }
}

private struct KeyRowIcon: View {
    let isPassphraseProtected: Bool
    let isSelected: Bool

    var body: some View {
        Image(systemName: isPassphraseProtected ? "lock.fill" : "key.fill")
            .font(.body.weight(.semibold))
            .sidebarRowIconTint(isSelected: isSelected)
            // 1:1 square cell with symmetric horizontal padding (owner
            // revision, follow-up round): the cell is square, the glyph
            // centers in it, and the leading pad equalizes the List's
            // content inset with the title spacing so the icon reads as
            // sitting in a square box at every sidebar width.
            .frame(width: AppControlMetrics.rowIconCellSize, height: AppControlMetrics.rowIconCellSize)
            .padding(.leading, AppControlMetrics.rowIconLeadingPadding)
    }
}

private struct KeyRowText: View {
    let key: SSHKeyItem
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // One line, middle-truncated (owner round 8 F5): a long
            // filename would wrap and balloon the row otherwise, and
            // middle truncation preserves both ends of a name.
            // Regular body weight unselected, semibold ONLY for the
            // selected row — the classic macOS sidebar pattern where
            // the selected item's label is the one emphasized label.
            Text(key.displayName)
                .font(isSelected ? .headline : .body)
                .lineLimit(1)
                .truncationMode(.middle)
            // The shared sidebar subtitle token (owner revision 2): the
            // header path label renders through this same style, so the
            // row captions and the header caption cannot drift apart.
            Text(key.displayComment)
                .sidebarSubtitleStyle()
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// The key type is identity information, so it never truncates (HIG M3,
/// lists-and-tables.md: preserve readability of text that might get
/// clipped): the badge is fixed-size and the secondary comment line takes
/// the ellipsis instead.
private struct KeyTypeBadge: View {
    let type: String

    var body: some View {
        Text(type)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize()
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(AppColors.chipFill, in: Capsule())
    }
}
