import AppKit
import SwiftUI

struct ExternalToolStatusBadge: View {
    let status: ExternalToolStatus

    var body: some View {
        Label {
            Text(status.title)
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(statusColor)
        }
        .font(.callout.weight(.semibold))
        .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
        .padding(.vertical, AppControlMetrics.pillVerticalPadding)
        .background(AppColors.statusTint(statusColor), in: Capsule())
        .accessibilityLabel("ssh-keygen status: \(status.title)")
    }

    private var systemImage: String {
        status.isAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private var statusColor: Color {
        status.isAvailable ? .green : .orange
    }
}
