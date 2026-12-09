import Observation
import SwiftUI

enum AppFormControlMetrics {
    static let height: CGFloat = 30
    static let labelSpacing: CGFloat = 6
}

struct AppFormMenuItem<SelectionValue: Hashable>: Identifiable {
    let title: String
    let value: SelectionValue

    var id: SelectionValue {
        value
    }
}

struct AppFormMenuPicker<SelectionValue: Hashable>: View {
    @Binding var selection: SelectionValue

    let items: [AppFormMenuItem<SelectionValue>]
    var help: String?

    init(
        selection: Binding<SelectionValue>,
        items: [AppFormMenuItem<SelectionValue>],
        help: String? = nil
    ) {
        _selection = selection
        self.items = items
        self.help = help
    }

    var body: some View {
        Picker(selection: $selection) {
            ForEach(items) { item in
                Text(item.title)
                    .tag(item.value)
            }
        } label: {
            Text(selectedTitle)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .help(help ?? "")
    }

    private var selectedTitle: String {
        items.first { $0.value == selection }?.title ?? String(describing: selection)
    }
}

struct AppFormMenuButton<SelectionValue: Hashable>: View {
    let title: String
    let systemImage: String?
    let items: [AppFormMenuItem<SelectionValue>]
    var help: String?
    let onSelect: (SelectionValue) -> Void

    var body: some View {
        Menu {
            ForEach(items) { item in
                Button(item.title) {
                    onSelect(item.value)
                }
            }
        } label: {
            if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .help(help ?? "")
        .accessibilityLabel(help ?? title)
    }
}

struct AppFormIconMenuButton<SelectionValue: Hashable>: View {
    let leadingSystemImage: String
    let items: [AppFormMenuItem<SelectionValue>]
    var help: String?
    let onSelect: (SelectionValue) -> Void

    var body: some View {
        Menu {
            ForEach(items) { item in
                Button(item.title) {
                    onSelect(item.value)
                }
            }
        } label: {
            Label(help ?? leadingSystemImage, systemImage: leadingSystemImage)
                .labelStyle(.iconOnly)
        }
        .help(help ?? "")
        .accessibilityLabel(help ?? leadingSystemImage)
    }
}

struct AppFormIconButton: View {
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(help ?? systemImage, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: AppControlMetrics.minHitSize, minHeight: AppControlMetrics.minHitSize)
        }
        .buttonStyle(.borderless)
        .help(help ?? "")
    }
}

@Observable
@MainActor
final class AsyncActionController {
    var errorMessage: String?
    var isPerforming = false

    @ObservationIgnored private var task: Task<Void, Never>?

    func run(
        operation: @escaping @MainActor () async throws -> Void,
        onSuccess: @escaping @MainActor () -> Void = {},
        onFailure: @escaping @MainActor (Error) -> Void = { _ in }
    ) {
        isPerforming = true
        errorMessage = nil
        task?.cancel()
        task = Task { @MainActor in
            do {
                try await operation()
                guard !Task.isCancelled else {
                    return
                }

                onSuccess()
            } catch is CancellationError {
                return
            } catch {
                errorMessage = error.localizedDescription
                isPerforming = false
                onFailure(error)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

/// Borderless icon button with an enforced ≥20pt hit target: the frame must
/// wrap the label *inside* the button, otherwise it only reserves layout
/// space and the tappable area stays glyph-sized (audit C3).
struct AppFormPlainIconButton: View {
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(help ?? systemImage, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: AppControlMetrics.minHitSize, minHeight: AppControlMetrics.minHitSize)
        }
        .buttonStyle(.borderless)
        .help(help ?? "")
    }
}

/// Persistent label naming a form field (phase 4, audit M1; round 6: body
/// scale, 13pt — the Xcode form-row label size, measured against
/// .subheadline's 11pt, .callout's 12pt, .headline's 13pt-semibold).
/// Placeholder text vanishes on typing, so every field also carries a visible
/// label naming it.
struct AppFormFieldLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.body)
    }
}

enum AppFieldShellMetrics {
    /// Canonical field corner radius: measured from the native system text
    /// field on this OS (arc spans 10px at 2x = 5pt from the corner to the
    /// steady edge) — no invented value.
    static let cornerRadius: CGFloat = 5
    /// Small fixed spacing between the label and the input (owner round 6:
    /// no big column gap — the label sits immediately inside the container).
    static let labelSpacing: CGFloat = 8
    static let horizontalInset: CGFloat = 8
    static let verticalInset: CGFloat = 4
}

/// ONE rounded container per field (phase 4, task 9, round 6): label + input
/// share a single field visual. The fill is the native field fill
/// (`controlBackgroundColor` — measured within 1/255 of the native field's
/// own dark-mode fill) so light/dark/increased-contrast adapt; the radius is
/// the measured native radius. When `isFocused`, the focus ring reads on the
/// WHOLE container: callers disable the inner control's own focus effect and
/// pass their focus state here; the ring (accent stroke + soft glow,
/// measured against the native ring) is drawn around the container.
struct AppFieldShell<Content: View>: View {
    let label: String
    var isFocused: Bool = false
    @ViewBuilder let content: () -> Content

    init(
        label: String,
        isFocused: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.label = label
        self.isFocused = isFocused
        self.content = content
    }

    var body: some View {
        HStack(alignment: .center, spacing: AppFieldShellMetrics.labelSpacing) {
            AppFormFieldLabel(title: label)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, AppFieldShellMetrics.horizontalInset)
        .padding(.vertical, AppFieldShellMetrics.verticalInset)
        .background(
            Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: AppFieldShellMetrics.cornerRadius, style: .continuous)
        )
        .overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: AppFieldShellMetrics.cornerRadius + 2.5, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.75), lineWidth: 1.5)
                    .shadow(color: Color.accentColor.opacity(0.4), radius: 2.5)
                    .allowsHitTesting(false)
            }
        }
    }
}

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
    @FocusState private var focused: Bool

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

    /// With a label: ONE container wraps label + input (round 6) — the
    /// input renders plain inside the shell and the focus ring reads on the
    /// whole container. Without a label: the plain native field, unchanged.
    var body: some View {
        if showsLabel {
            AppFieldShell(label: label, isFocused: focused) {
                inputField
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .focusEffectDisabled()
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

/// Inline validation copy shown adjacent to its field (phase 4, task 4).
/// One component so every sheet error uses the system destructive color.
struct FormErrorText: View {
    let message: String

    var body: some View {
        Text(message)
            .appSheetSupportingText()
            .foregroundStyle(.red)
    }
}

/// Shared field-hint copy shown under an input (phase 4, task 8 round 3):
/// caption-scale, secondary color. One component so every hint on every
/// sheet renders identically; call sites may add modifiers such as
/// `lineLimit` on top.
struct FormHintText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
