import SwiftUI

/// Sidebar row content: icon, headline, comment, type badge. The sidebar
/// `List` paints selection and hover; this view draws no row chrome.
struct SSHKeyRow: View {
    let key: SSHKeyItem

    var body: some View {
        HStack(spacing: 10) {
            KeyRowIcon(isPassphraseProtected: key.isPassphraseProtected)
            KeyRowText(key: key)
            Spacer()
            KeyTypeBadge(type: key.type)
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
            Text(key.displayName)
                .font(.headline)
            Text(key.comment)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct KeyTypeBadge: View {
    let type: String

    var body: some View {
        Text(type)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }
}
