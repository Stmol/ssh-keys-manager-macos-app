import SwiftUI

/// A native pop-up whose ideal width fits the widest option. It can also
/// stretch to fill a form column without changing its native height.
struct AppFormPopUpButton<Value: CaseIterable & Equatable>: NSViewRepresentable {
    @Binding var selection: Value
    let title: KeyPath<Value, String>

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSPopUpButton {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.addItems(withTitles: context.coordinator.options.map { $0[keyPath: title] })
        popUp.target = context.coordinator
        popUp.action = #selector(Coordinator.selectionDidChange(_:))
        return popUp
    }

    func updateNSView(_ popUp: NSPopUpButton, context: Context) {
        // Refresh the binding and read the committed value from this render pass.
        context.coordinator.selection = $selection
        if let index = context.coordinator.options.firstIndex(of: selection),
           index != popUp.indexOfSelectedItem {
            popUp.selectItem(at: index)
        }
    }

    final class Coordinator: NSObject {
        let options = Array(Value.allCases)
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
