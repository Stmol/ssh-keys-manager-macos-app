import AppKit
import SwiftUI

/// Commands shared by the Keys and Config tabs in the Edit and View menus.
struct TabCommands: Commands {
    let model: AppModel

    @FocusedValue(\.detailFieldValue) private var detailFieldValue
    @FocusedValue(\.detailTab) private var detailTab

    private var canCopyField: Bool {
        detailFieldValue != nil && detailTab == model.selectedTab && !model.hasActiveSheet
    }

    var body: some Commands {
        CommandGroup(after: .pasteboard) {
            Button(L10n.text("Copy Field")) {
                guard canCopyField else { return }
                model.copyDetailValue(detailFieldValue)
            }
            .disabled(!canCopyField)
        }

        CommandGroup(after: .toolbar) {
            ForEach(AppTab.allCases) { tab in
                Button(L10n.text("Show \(tab.title)")) {
                    model.selectedTab = tab
                }
                .keyboardShortcut(tab.keyboardShortcut, modifiers: .command)
            }
        }
    }
}
