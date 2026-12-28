import AppKit
import SwiftUI

/// The "Show app icon" presence setting: one pop-up picker with the three
/// mutually exclusive presence modes, replacing the former "Show in Menu
/// Bar" / "Minimize to Menu Bar" toggle pair. The row description names
/// the current mode's behavior (HIG writing.md: "If the setting label
/// isn't enough, add an explanation"); the change applies immediately
/// through the presence coordinator, without reopening Settings.
struct MenuBarSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            HStack(alignment: .center) {
                SettingsRowLabel(
                    title: "Show app icon",
                    description: model.appPresenceMode.settingsDescription
                )
                Spacer(minLength: 0)

                AppFormMenuPicker(
                    selection: $model.appPresenceMode,
                    items: AppPresenceMode.allCases.map {
                        AppFormMenuItem(title: $0.title, value: $0)
                    },
                    help: "Choose where the app is shown while it runs"
                )
            }
        } header: {
            Text("Menu Bar")
        }
    }
}
