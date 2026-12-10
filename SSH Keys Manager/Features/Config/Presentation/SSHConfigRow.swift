import SwiftUI

/// Sidebar row content: icon, host, hostname, user badge, reachability
/// indicator. The sidebar `List` paints selection and hover; this view draws
/// no row chrome.
struct SSHConfigRow: View {
    let entry: SSHConfigEntry
    let status: SSHConfigHostReachabilityStatus?

    var body: some View {
        HStack(spacing: 10) {
            ConfigRowIcon()
            ConfigRowText(entry: entry)
                .layoutPriority(1)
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

/// Symbol-based reachability status: the SHAPE carries the state for
/// people who cannot rely on color alone (HIG L5, accessibility.md:
/// "Convey information with more than color") — checkmark = reachable,
/// xmark = unreachable, exclamation = check error, dashed circle =
/// check still running (pulsing, secondary, and static when the user
/// reduced motion). Help and accessibility label carry the same state as
/// text.
private struct ConfigHostReachabilityIndicator: View {
    let status: SSHConfigHostReachabilityStatus

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: symbolName)
            .font(.caption2)
            .foregroundStyle(indicatorColor)
            .symbolEffect(.pulse, isActive: status == .checking && !reduceMotion)
            .help(helpText)
            .accessibilityLabel(helpText)
    }

    private var symbolName: String {
        switch status {
        case .checking:
            return "circle.dashed"
        case .reachable:
            return "checkmark.circle.fill"
        case .unreachable:
            return "xmark.circle.fill"
        case .error:
            return "exclamationmark.circle.fill"
        }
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

private struct ConfigUserBadge: View {
    let user: String

    private var maximumTextWidth: CGFloat? {
        user.count > 16 ? 92 : nil
    }

    var body: some View {
        Text(user)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: maximumTextWidth)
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
            Text(entry.hostName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
