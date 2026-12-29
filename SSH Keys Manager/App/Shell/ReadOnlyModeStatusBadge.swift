import SwiftUI

/// A passive status indicator shared by the Keys and Config detail toolbars.
struct ReadOnlyModeStatusBadge: View {
    @ScaledMetric(relativeTo: .caption2) private var badgeHeight: CGFloat = 22

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "checkmark.circle.fill")
                .frame(width: badgeHeight, height: badgeHeight)
            Text("Read-only")
                .padding(.trailing, AppControlMetrics.pillHorizontalPadding)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.green)
        .fixedSize()
        .background(AppColors.statusTint(.green), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Read-only mode is enabled")
    }
}
