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

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rowContent(showsBadge: true)
            rowContent(showsBadge: false)
        }
    }

    private func rowContent(showsBadge: Bool) -> some View {
        HStack(spacing: 10) {
            KeyRowIcon(isPassphraseProtected: key.isPassphraseProtected)
            // Flexible with a small ideal (see SSHConfigRow): the text
            // claims all leftover width, and the 60pt ideal is the
            // guaranteed minimum the title keeps before the badge variant
            // is abandoned.
            KeyRowText(key: key)
                .frame(idealWidth: 60, maxWidth: .infinity, alignment: .leading)
            if showsBadge {
                KeyTypeBadge(type: key.type)
            }
        }
    }
}

private struct KeyRowIcon: View {
    let isPassphraseProtected: Bool

    var body: some View {
        Image(systemName: isPassphraseProtected ? "lock.fill" : "key.fill")
            .font(.body.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: 24)
    }
}

private struct KeyRowText: View {
    let key: SSHKeyItem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // One line, middle-truncated (owner round 8 F5): a long
            // filename would wrap and balloon the row otherwise, and
            // middle truncation preserves both ends of a name.
            Text(key.displayName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(key.comment)
                .font(.caption)
                .foregroundStyle(.secondary)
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
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }
}
