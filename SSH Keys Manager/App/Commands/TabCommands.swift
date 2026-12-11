import AppKit
import SwiftUI

/// Numbered window-area commands in the View menu (system Show Toolbar and
/// tab bar items stay untouched above them).
struct TabCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            ForEach(AppTab.allCases) { tab in
                Button("Show \(tab.title)") {
                    model.selectedTab = tab
                }
                .keyboardShortcut(tab.keyboardShortcut, modifiers: .command)
            }
        }
    }
}
