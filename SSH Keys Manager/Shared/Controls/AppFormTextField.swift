import Observation
import SwiftUI

struct AppFormTextField: View {
    enum InputMode {
        case text
        case secure
    }

    private let label: String
    private let placeholder: String?
    private let showsLabel: Bool
    private let inputMode: InputMode
    @Binding private var text: String

    init(
        _ label: String,
        placeholder: String? = nil,
        text: Binding<String>,
        inputMode: InputMode = .text,
        showsLabel: Bool = true
    ) {
        self.label = label
        self.placeholder = placeholder
        self.showsLabel = showsLabel
        self.inputMode = inputMode
        self._text = text
    }

    /// With a label: one row of a form capsule (round 7) — the leading
    /// `.body` label sits OUTSIDE the input fill, the NATIVE field taking
    /// the remainder, keeping its own native fill and focus ring. Without a
    /// label: the plain native field.
    var body: some View {
        if showsLabel {
            HStack(alignment: .center, spacing: AppFormCapsuleMetrics.labelSpacing) {
                AppFormFieldLabel(title: label)
                inputField
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            inputField
        }
    }

    @ViewBuilder private var inputField: some View {
        switch inputMode {
        case .text:
            TextField(placeholder ?? "", text: $text)
                .accessibilityLabel(label)
        case .secure:
            SecureField(placeholder ?? "", text: $text)
                .accessibilityLabel(label)
        }
    }
}
