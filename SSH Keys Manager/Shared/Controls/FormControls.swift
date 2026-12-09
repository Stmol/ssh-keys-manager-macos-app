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

/// Persistent caption label naming a form field (phase 4, audit M1).
/// Placeholder text vanishes on typing, so every field also carries a visible
/// label naming it.
struct AppFormFieldLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
    }
}

enum AppFormRowMetrics {
    /// Xcode-style leading-label column (~120-140pt in Xcode's forms; sized
    /// to each sheet's labels). A minimum, never a clip: larger Dynamic Type
    /// grows the column instead of truncating the label.
    static let labelColumn: CGFloat = 120
    static let spacing: CGFloat = 10
}

/// Single-row form field (phase 4, task 9): a leading label in a fixed-width
/// aligned column, the control filling the remainder — the macOS form
/// convention (System Settings, Xcode), replacing the stacked iOS pattern.
/// Sheets pass the same column width to every row (and to hint/error rows
/// with an empty label) so the columns align.
struct AppFormRow<Control: View>: View {
    let label: String
    var labelColumn: CGFloat = AppFormRowMetrics.labelColumn
    @ViewBuilder let control: () -> Control

    init(
        label: String,
        labelColumn: CGFloat = AppFormRowMetrics.labelColumn,
        @ViewBuilder control: @escaping () -> Control
    ) {
        self.label = label
        self.labelColumn = labelColumn
        self.control = control
    }

    var body: some View {
        HStack(alignment: .center, spacing: AppFormRowMetrics.spacing) {
            AppFormFieldLabel(title: label)
                .frame(minWidth: labelColumn, alignment: .leading)
            control()
                .frame(maxWidth: .infinity, alignment: .leading)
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

    var body: some View {
        VStack(alignment: .leading, spacing: AppFormControlMetrics.labelSpacing) {
            if showsLabel {
                AppFormFieldLabel(title: label)
            }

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
