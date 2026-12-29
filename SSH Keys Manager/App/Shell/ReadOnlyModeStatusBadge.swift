import SwiftUI

/// A passive status indicator shared by the Keys and Config detail toolbars.
struct ReadOnlyModeStatusBadge: View {
    @ScaledMetric(relativeTo: .caption2) private var badgeHeight: CGFloat = 22

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .frame(width: badgeHeight, height: badgeHeight)
            Text("Read-only")
                .foregroundStyle(.primary)
                .padding(.trailing, AppControlMetrics.pillHorizontalPadding)
        }
        .font(.caption2.weight(.semibold))
        .fixedSize()
        .background(AppColors.statusTint(.green), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Read-only mode is enabled")
        .accessibilityAddTraits(.isStaticText)
    }
}
