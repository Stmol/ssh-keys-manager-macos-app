import AppKit
import SwiftUI

struct MenuBarSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SettingsToggleRow(
                title: "Show in Menu Bar",
                description: "Show the app's icon in the menu bar with quick access to your recent keys.",
                help: "Show or hide the app's menu bar icon",
                isOn: $model.showsMenuBarItem
            )

            SettingsToggleRow(
                title: "Minimize to Menu Bar",
                description: "Hides the Dock icon and keeps the app available from the menu bar when the yellow window button is clicked.",
                help: "Hide the app in the menu bar instead of minimizing it to the Dock",
                isOn: $model.isMinimizeToMenuBarEnabled
            )
        } header: {
            Text("Menu Bar")
        }
    }
}
