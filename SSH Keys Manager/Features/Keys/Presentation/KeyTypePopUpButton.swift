import SwiftUI

/// Native full-width pop-up for the Generate sheet's Key type row (round 12,
/// owner correction): the SwiftUI menu picker sizes its bezel to the widest
/// menu item and ignores the proposed width (measured 117.5pt regardless of
/// the frame), so its trailing edge cannot reach the row's end like the text
/// fields below. `NSPopUpButton` is the same native control SwiftUI wraps,
/// accepts any proposed frame, and keeps the native bezel, menu behavior,
/// keyboard focus, and accessibility (AXPopUpButton) — the view fills the
/// row's remaining width while `fixedSize` on the caller's side keeps the
/// native bezel height.
struct KeyTypePopUpButton: NSViewRepresentable {
    @Binding var selection: SSHKeyGenerationType

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSPopUpButton {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.addItems(withTitles: SSHKeyGenerationType.allCases.map(\.title))
        popUp.target = context.coordinator
        popUp.action = #selector(Coordinator.selectionDidChange(_:))
        context.coordinator.syncSelection(of: popUp)
        return popUp
    }

    func updateNSView(_ popUp: NSPopUpButton, context: Context) {
        // Sync from the struct's current `selection`, and keep the
        // coordinator's binding current. The Binding captured once in
        // `makeCoordinator` goes stale: during the render pass that follows
        // a selection it still returned the pre-update value, so syncing
        // the popup through it wrote the old type back and visually
        // reverted the user's choice. Reading `selection` here sees the
        // committed state, and refreshing the coordinator's reference
        // keeps the target-action write on the live binding.
        context.coordinator.selection = $selection

        let titles = SSHKeyGenerationType.allCases.map(\.title)
        if let index = titles.firstIndex(of: selection.title),
           index != popUp.indexOfSelectedItem {
            popUp.selectItem(at: index)
        }
    }

    final class Coordinator: NSObject {
        var selection: Binding<SSHKeyGenerationType>

        init(selection: Binding<SSHKeyGenerationType>) {
            self.selection = selection
        }

        @objc func selectionDidChange(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard index >= 0, index < SSHKeyGenerationType.allCases.count else {
                return
            }
            selection.wrappedValue = SSHKeyGenerationType.allCases[index]
        }

        func syncSelection(of popUp: NSPopUpButton) {
            let titles = SSHKeyGenerationType.allCases.map(\.title)
            if let index = titles.firstIndex(of: selection.wrappedValue.title),
               index != popUp.indexOfSelectedItem {
                popUp.selectItem(at: index)
            }
        }
    }
}
