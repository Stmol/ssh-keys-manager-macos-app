import AppKit
import SwiftUI

struct ExternalToolStatusBadge: View {
    let status: ExternalToolStatus

    var body: some View {
        Label(status.title, systemImage: systemImage)
            .font(.callout.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, AppControlMetrics.pillHorizontalPadding)
            .padding(.vertical, AppControlMetrics.pillVerticalPadding)
            .background(backgroundColor, in: Capsule())
            .accessibilityLabel("ssh-keygen status: \(status.title)")
    }

    private var systemImage: String {
        status.isAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private var foregroundColor: Color {
        status.isAvailable ? .green : .orange
    }

    private var backgroundColor: Color {
        AppColors.statusTint(foregroundColor)
    }
}
