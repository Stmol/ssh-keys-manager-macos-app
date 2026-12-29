import SwiftUI

struct AppButton: View {
    private let title: String
    private let systemImage: String?
    private let tone: AppButtonTone
    private let deliberate: Bool
    private let expands: Bool
    private let action: () -> Void

    /// With `tone: .destructive`, `deliberate: true` keeps the destructive
    /// role (VoiceOver announces the trait) but renders the button as a
    /// normal default button: people deliberately chose this action, so it
    /// is not styled as a destructive warning (`alerts.md › Buttons`,
    /// audit M4).
    init(
        _ title: String,
        systemImage: String? = nil,
        tone: AppButtonTone = .secondary,
        deliberate: Bool = false,
        expands: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.deliberate = deliberate
        self.expands = expands
        self.action = action
    }

    var body: some View {
        switch tone {
        case .primary:
            Button(action: action) { label }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        case .contentPrimary:
            Button(action: action) { label }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        case .secondary:
            Button(action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        case .destructive:
            Button(role: .destructive, action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        }
    }

    @ViewBuilder private var label: some View {
        if tone == .destructive, deliberate {
            labelContent
                .foregroundStyle(.primary)
        } else {
            labelContent
        }
    }

    @ViewBuilder private var labelContent: some View {
        if let systemImage {
            Label(title, systemImage: systemImage)
        } else {
            Text(title)
        }
    }
}
