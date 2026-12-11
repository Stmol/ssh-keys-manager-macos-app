import SwiftUI

/// Sidebar row content: icon, host, hostname, user badge, reachability
/// indicator. The sidebar `List` paints selection and hover; this view draws
/// no row chrome. The user badge is identity: it never shrinks or truncates
/// when the column narrows — instead the row adapts like responsive web
/// layout (owner decision, PR #17 review round 3): while the full row fits,
/// everything renders; once the column is too narrow for the intrinsic badge,
/// the badge hides and the host name line keeps the whole width. The badge
/// is never clipped and never drives the title to zero, so no row can
/// overflow the sidebar's right edge.
struct SSHConfigRow: View {
    let entry: SSHConfigEntry
    let status: SSHConfigHostReachabilityStatus?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rowContent(showsBadge: true)
            rowContent(showsBadge: false)
        }
    }

    private func rowContent(showsBadge: Bool) -> some View {
        HStack(spacing: 10) {
            ConfigRowIcon()
            // Flexible with a small ideal: the text claims all leftover
            // width in the chosen variant, but ViewThatFits measures the
            // variant's ideal against the column — the 60pt ideal is the
            // guaranteed minimum the title keeps before the badge variant
            // is abandoned.
            ConfigRowText(entry: entry)
                .frame(idealWidth: 60, maxWidth: .infinity, alignment: .leading)
            if showsBadge, let user = entry.user {
                ConfigUserBadge(user: user)
            }
            if let status {
                ConfigHostReachabilityIndicator(status: status)
            }
        }
    }
}

/// Symbol-based reachability status: a plain color dot (owner decision,
/// PR #17 remark 3 — Apple Mail-style dots, reverting the shape-distinct
/// symbol experiment) with color + help + accessibility label carrying
/// the state; the dot pulses only while a check is running, and not at
/// all when the user reduced motion.
private struct ConfigHostReachabilityIndicator: View {
    let status: SSHConfigHostReachabilityStatus

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "circle.fill")
            .font(.caption2)
            .foregroundStyle(indicatorColor)
            .symbolEffect(.pulse, isActive: status == .checking && !reduceMotion)
            .help(helpText)
            .accessibilityLabel(helpText)
    }

    private var indicatorColor: Color {
        switch status {
        case .checking:
            return .secondary
        case .reachable:
            return .green
        case .unreachable:
            return .red
        case .error:
            return .orange
        }
    }

    private var helpText: String {
        switch status {
        case .checking:
            return "Checking host reachability"
        case .reachable:
            return "Host is reachable"
        case .unreachable:
            return "Host is unreachable"
        case .error:
            return "Host check failed"
        }
    }
}

/// The user badge is identity information: it renders at its intrinsic
/// width when the column allows it (owner decision, PR #17 remark 4), and
/// the row's `ViewThatFits` drops to the badgeless variant when the column
/// is genuinely too narrow (owner decision, review round 3). A very long
/// user no longer makes the badge vanish at EVERY width (owner round 8 F6):
/// the text caps at a maximum width and truncates in the middle, so wide
/// columns still show the badge, and the full user string survives on
/// hover and for accessibility.
private struct ConfigUserBadge: View {
    private static let maximumTextWidth: CGFloat = 92

    let user: String

    var body: some View {
        Text(user)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: Self.maximumTextWidth)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .help(user)
            .accessibilityLabel(user)
    }
}

private struct ConfigRowIcon: View {
    var body: some View {
        Image(systemName: "server.rack")
            .font(.body.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: 24)
    }
}

private struct ConfigRowText: View {
    let entry: SSHConfigEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.host)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(entry.hostName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
