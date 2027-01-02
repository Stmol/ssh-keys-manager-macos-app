import SwiftUI

/// A native pop-up whose ideal width fits the widest option. It can also
/// stretch to fill a form column without changing its native height.
struct AppFormPopUpButton<Value: CaseIterable & Equatable>: NSViewRepresentable {
    @Binding var selection: Value
    private let options: [Value]
    private let titles: [String]

    init(selection: Binding<Value>, options: [Value] = Array(Value.allCases), title: KeyPath<Value, String>) {
        _selection = selection
        // Resolve labels while SwiftUI is tracking the parent view's language.
        self.options = options
        titles = options.map { $0[keyPath: title] }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSPopUpButton {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.target = context.coordinator
        popUp.action = #selector(Coordinator.selectionDidChange(_:))
        return popUp
    }

    func updateNSView(_ popUp: NSPopUpButton, context: Context) {
        // Refresh the binding and read the committed value from this render pass.
        context.coordinator.selection = $selection
        context.coordinator.options = options
        if popUp.itemTitles != titles {
            popUp.removeAllItems()
            popUp.addItems(withTitles: titles)
            popUp.invalidateIntrinsicContentSize()
        }
        if let index = context.coordinator.options.firstIndex(of: selection),
           index != popUp.indexOfSelectedItem {
            popUp.selectItem(at: index)
        }
    }

    final class Coordinator: NSObject {
        var options: [Value] = []
        var selection: Binding<Value>

        init(selection: Binding<Value>) {
            self.selection = selection
        }

        @objc func selectionDidChange(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard options.indices.contains(index) else { return }
            selection.wrappedValue = options[index]
        }
    }
}
