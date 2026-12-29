import SwiftUI

struct AppEmptyStateView: View {
    let content: AppEmptyStateContent

    var body: some View {
        ZStack {
            Color.clear

            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 12) {
                    Image(systemName: content.systemImage)
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(.secondary)

                    Text(content.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    Text(content.message)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let primaryAction = content.primaryAction {
                        AppButton(
                            primaryAction.title,
                            systemImage: primaryAction.systemImage,
                            tone: .contentPrimary,
                            action: primaryAction.action
                        )
                        .disabled(!primaryAction.isEnabled)
                        .padding(.top, 12)
                    }
                }
                .frame(maxWidth: 360)

                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
