import SwiftUI

struct ReadOnlyModeStatusBadge: View {
    let disableReadOnlyMode: () -> Void

    @State private var isHovered = false
    @ScaledMetric(relativeTo: .caption2) private var badgeHeight: CGFloat = 22

    var body: some View {
        Button(action: disableReadOnlyMode) {
            HStack(spacing: 0) {
                Group {
                    if isHovered {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white, Color(nsColor: .darkGray))
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
                .frame(width: badgeHeight, height: badgeHeight)
                Text("Read-only")
                    .foregroundStyle(.primary)
                    .padding(.trailing, AppControlMetrics.pillHorizontalPadding)
            }
            .font(.caption2.weight(.semibold))
            .fixedSize()
            .background(AppColors.statusTint(.green), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Turn off read-only mode")
        .accessibilityLabel("Turn off read-only mode")
    }
}
