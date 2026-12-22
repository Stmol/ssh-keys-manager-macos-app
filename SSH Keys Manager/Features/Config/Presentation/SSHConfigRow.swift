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
    /// Driven by the list's single selection binding: click, arrow-key,
    /// and search-filtered selection all flow through it (one behavior,
    /// one path). Mirrors SSHKeyRow's treatment: accent-color icon,
    /// regular title, ONLY the selected row emphasized. The selected
    /// row's icon color comes from the shared SidebarRowIconTint
    /// (primary when focused, accent when unfocused — see SSHKeyRow).
    let isSelected: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rowContent(showsBadge: true)
            rowContent(showsBadge: false)
        }
    }

    private func rowContent(showsBadge: Bool) -> some View {
        HStack(spacing: AppControlMetrics.rowIconTitleSpacing) {
            ConfigRowIcon(isSelected: isSelected)
            // Flexible with a small ideal: the text claims all leftover
            // width in the chosen variant, but ViewThatFits measures the
            // variant's ideal against the column — the 60pt ideal is the
            // guaranteed minimum the title keeps before the badge variant
            // is abandoned.
            ConfigRowText(entry: entry, isSelected: isSelected)
                .frame(idealWidth: 60, maxWidth: .infinity, alignment: .leading)
            if showsBadge, let user = entry.user {
                ConfigUserBadge(user: user)
            }
            if let status {
                ConfigHostReachabilityIndicator(status: status, isSelected: isSelected)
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
    /// Driven by the row's single selection binding (one behavior, one
    /// path): the dot deepens on the selected row through the shared
    /// AppColors.statusDot recipe so it stays clearly apart from the
    /// light glass selection fill (owner revision, PR #21 follow-up).
    let isSelected: Bool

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
            return AppColors.statusDot(.green, isSelected: isSelected)
        case .unreachable:
            return AppColors.statusDot(.red, isSelected: isSelected)
        case .error:
            return AppColors.statusDot(.orange, isSelected: isSelected)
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

/// The user badge is identity information with EXACTLY the Keys tab's
/// badge behavior (owner decision, review round 10, overruling the round-8
/// F6 cap): `.fixedSize()` — it renders at its intrinsic width, never
/// truncates, never shrinks. The row's `ViewThatFits` drops to the
/// badgeless variant when the column is genuinely too narrow (owner's
/// standing round-3 decision), and the full user string survives on hover
/// and for accessibility. The owner accepts the disclosed trade-off: a
/// user long enough that its intrinsic badge exceeds even the max column
/// width renders no badge at any width.
private struct ConfigUserBadge: View {
    let user: String

    var body: some View {
        Text(user)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize()
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(AppColors.chipFill, in: Capsule())
            .help(user)
            .accessibilityLabel(user)
    }
}

private struct ConfigRowIcon: View {
    let isSelected: Bool

    var body: some View {
        Image(systemName: "server.rack")
            .font(.body.weight(.semibold))
            .sidebarRowIconTint(isSelected: isSelected)
            // 1:1 square cell with symmetric horizontal padding (owner
            // revision, follow-up round) — mirrors KeyRowIcon through the
            // same AppControlMetrics tokens.
            .frame(width: AppControlMetrics.rowIconCellSize, height: AppControlMetrics.rowIconCellSize)
            .padding(.leading, AppControlMetrics.rowIconLeadingPadding)
    }
}

private struct ConfigRowText: View {
    let entry: SSHConfigEntry
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // Regular body weight unselected, semibold ONLY for the
            // selected row — the classic macOS sidebar pattern where
            // the selected item's label is the one emphasized label.
            Text(entry.host)
                .font(isSelected ? .headline : .body)
                .lineLimit(1)
                .truncationMode(.tail)
            // The shared sidebar subtitle token (owner revision 2): the
            // header path label renders through this same style.
            Text(entry.hostName)
                .sidebarSubtitleStyle()
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
