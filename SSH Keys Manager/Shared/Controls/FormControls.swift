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

/// Icon-only menu button (e.g. the IdentityFile key-picker chip in property
/// rows). The label carries a ≥28pt minimum frame so the whole chip area is
/// the hit target — the frame must wrap the label *inside* the menu label,
/// otherwise it only reserves layout space and the tappable area stays
/// glyph-sized (HIG L3; the desktop hit-target default, 02-design-system
/// §3).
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
                .frame(minWidth: AppControlMetrics.controlMinHit, minHeight: AppControlMetrics.controlMinHit)
        }
        .help(help ?? "")
        .accessibilityLabel(help ?? leadingSystemImage)
    }
}

/// Borderless icon button with a ≥28pt hit frame: the frame must wrap the
/// label *inside* the button, otherwise it only reserves layout space and
/// the tappable area stays glyph-sized (audit C3; HIG L3 raised the frame
/// from the old 20pt hard minimum to the 28pt desktop default,
/// 02-design-system §3).
struct AppFormIconButton: View {
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(help ?? systemImage, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: AppControlMetrics.controlMinHit, minHeight: AppControlMetrics.controlMinHit)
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

/// Borderless icon button with an enforced ≥28pt hit frame (HIG L3 raised
/// it from the old 20pt hard minimum to the desktop default,
/// 02-design-system §3): the frame must wrap the label *inside* the
/// button, otherwise it only reserves layout space and the tappable area
/// stays glyph-sized (audit C3).
struct AppFormPlainIconButton: View {
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(help ?? systemImage, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: AppControlMetrics.controlMinHit, minHeight: AppControlMetrics.controlMinHit)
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

enum AppFormCapsuleMetrics {
    /// Canonical grouped-container radius: measured from the native group
    /// container on this OS (GroupBox — the System Settings inset-group
    /// style): the corner arc reads 17-18px at 2x under the same
    /// AA-threshold method that reads the native field's 5pt radius as
    /// 9-10px, i.e. the native 10pt group radius. No invented value.
    static let cornerRadius: CGFloat = 10
    /// Inner padding of the capsule around its rows.
    static let innerPadding: CGFloat = 12
    /// Vertical spacing between rows (and around the hairline Dividers).
    static let rowSpacing: CGFloat = 10
    /// Small fixed spacing between a row's leading label and its input
    /// (owner round 6/7: no big label column — the label leads the input).
    static let labelSpacing: CGFloat = 8
}

/// ONE shared rounded capsule per form/section (phase 4, task 9, rounds 7-8,
/// Rex grouping): every field row of the section sits inside a single
/// rounded container with hairline `Divider`s between rows. The fill and
/// radius are the native grouped container's (`.quinary` — measured
/// pixel-identical to the native GroupBox fill; 10pt radius), so
/// light/dark/increased-contrast adapt. Rows are `GridRow`s: the Grid's
/// first column sizes itself to the LONGEST label on the capsule, so every
/// input starts at the same leading x (round 8 — no "staircase"; the column
/// is content-sized, never a fixed width, and grows with Dynamic Type).
/// Hints and errors render BELOW the capsule, full width from its left
/// edge. Rows center vertically by default; a capsule whose input is a
/// TALL control (e.g. the multi-line comment textarea, round 10) passes
/// `.top` so the label pins to the input's first line instead of its
/// vertical middle.
struct AppFormCapsule<Content: View>: View {
    @ViewBuilder let content: () -> Content
    let verticalAlignment: VerticalAlignment

    init(
        verticalAlignment: VerticalAlignment = .center,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.verticalAlignment = verticalAlignment
        self.content = content
    }

    var body: some View {
        Grid(
            alignment: Alignment(horizontal: .leading, vertical: verticalAlignment),
            horizontalSpacing: AppFormCapsuleMetrics.labelSpacing,
            verticalSpacing: AppFormCapsuleMetrics.rowSpacing
        ) {
            content()
        }
        .padding(AppFormCapsuleMetrics.innerPadding)
        .background(
            .quinary,
            in: RoundedRectangle(cornerRadius: AppFormCapsuleMetrics.cornerRadius, style: .continuous)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Full-width hairline between the rows of a form capsule. `columns` must
/// match the capsule's row cell count so the line spans the capsule width.
struct AppFormCapsuleDivider: View {
    var columns: Int = 2

    var body: some View {
        GridRow {
            Divider()
                .gridCellColumns(columns)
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

/// Body-scale supporting text on sheets (formerly in SectionHeader.swift):
/// fixed vertical size so multiline copy never truncates.
private struct AppSheetSupportingTextModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    func appSheetSupportingText() -> some View {
        modifier(AppSheetSupportingTextModifier())
    }
}
