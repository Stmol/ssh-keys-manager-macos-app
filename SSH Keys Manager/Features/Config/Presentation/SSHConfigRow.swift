import SwiftUI

/// Sidebar row content: icon, host, hostname, user badge, reachability
/// indicator. The sidebar `List` paints selection and hover; this view draws
/// no row chrome. The user badge is identity: it never shrinks when the
/// column narrows (owner decision, PR #17 remark 4) — the host name line
/// takes the ellipsis instead, which is why `ConfigRowText` carries no
/// layout priority.
struct SSHConfigRow: View {
    let entry: SSHConfigEntry
    let status: SSHConfigHostReachabilityStatus?

    var body: some View {
        HStack(spacing: 10) {
            ConfigRowIcon()
            ConfigRowText(entry: entry)
            Spacer()
            if let user = entry.user {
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

/// The user badge is identity information, so it never truncates or shrinks
/// (owner decision, PR #17 remark 4): it always renders at its intrinsic
/// width, and the row's host name line takes the ellipsis instead. The
/// former width cap is gone by the same decision — a long user name is
/// preferred over a clipped one at every column width.
private struct ConfigUserBadge: View {
    let user: String

    var body: some View {
        Text(user)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: Capsule())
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
