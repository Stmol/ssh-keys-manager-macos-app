import SwiftUI

struct StatusBadge: View {
    enum Style {
        case success
        case warning
        case dismiss
    }

    let title: Text
    let style: Style

    @ScaledMetric(relativeTo: .caption2) private var badgeHeight: CGFloat = 22

    var body: some View {
        let tint: Color = style == .warning ? .orange : .green
        HStack(spacing: 0) {
            Group {
                if style == .dismiss {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white, Color(nsColor: .darkGray))
                } else {
                    Image(systemName: style == .warning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(tint)
                }
            }
            .frame(width: badgeHeight, height: badgeHeight)
            .accessibilityHidden(true)
            title
                .foregroundStyle(.primary)
                .padding(.trailing, AppControlMetrics.pillHorizontalPadding)
        }
        .font(.caption2.weight(.semibold))
        .fixedSize()
        .background(AppColors.statusTint(tint), in: Capsule())
        .contentShape(Capsule())
    }
}
