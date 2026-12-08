import Observation
import SwiftUI

enum AppFormControlMetrics {
    static let height: CGFloat = 30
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
    var width: CGFloat?
    var help: String?

    @State private var isHovered = false

    init(
        selection: Binding<SelectionValue>,
        items: [AppFormMenuItem<SelectionValue>],
        width: CGFloat? = nil,
        help: String? = nil
    ) {
        _selection = selection
        self.items = items
        self.width = width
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
        .buttonStyle(.borderless)
        .labelsHidden()
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            if isHovered {
                Capsule().fill(.quaternary)
            }
        }
        .onHover { hovering in
            isHovered = hovering
        }
        .frame(width: width, alignment: .trailing)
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
        }
        .buttonStyle(.borderless)
        .frame(minWidth: AppControlMetrics.minHitSize, minHeight: AppControlMetrics.minHitSize)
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

struct AppFormPlainIconButton: View {
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(help ?? systemImage, systemImage: systemImage)
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .frame(minWidth: AppControlMetrics.minHitSize, minHeight: AppControlMetrics.minHitSize)
        .help(help ?? "")
    }
}

struct AppFormTextField: View {
    enum InputMode {
        case text
        case secure
    }

    private let placeholder: String
    private let inputMode: InputMode
    @Binding private var text: String

    init(_ placeholder: String, text: Binding<String>, inputMode: InputMode = .text) {
        self.placeholder = placeholder
        self.inputMode = inputMode
        self._text = text
    }

    var body: some View {
        inputField
    }

    @ViewBuilder private var inputField: some View {
        switch inputMode {
        case .text:
            TextField(placeholder, text: $text)
        case .secure:
            SecureField(placeholder, text: $text)
        }
    }
}
