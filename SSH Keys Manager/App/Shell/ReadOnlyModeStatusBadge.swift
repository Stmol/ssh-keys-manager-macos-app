import SwiftUI

/// Read-only status chip at the trailing edge of the window header while the
/// app runs in read-only mode. It reports state; it is not an action. Per the
/// owner's decision (PR #17 review round 4) it is the PRE-migration design's
/// badge restored: green text on a light-green thin capsule — the same shape
/// vocabulary as the list badges (caption2 semibold, 8/4 padding) — and it
/// opts out of the toolbar's shared Liquid Glass background so it never
/// takes the glassy pill treatment of the tab bar.
struct ReadOnlyModeStatusBadge: View {
    var body: some View {
        Label("Read-only", systemImage: "checkmark.circle.fill")
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.green)
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(AppColors.statusTint(.green), in: Capsule())
            .accessibilityLabel("Read-only mode is enabled")
    }
}
