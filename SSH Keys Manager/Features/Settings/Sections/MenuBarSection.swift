import SwiftUI

struct MenuBarSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            HStack {
                SettingsRowLabel(
                    title: "Show app icon",
                    description: "Choose where the app icon appears. In Menu bar only, minimizing the main window hides it."
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                AppFormPopUpButton(selection: $model.appPresenceMode, title: \.title)
                    .fixedSize()
                    .accessibilityLabel("Show app icon")
                    .help(model.appPresenceMode.settingsDescription)
            }
        } header: {
            Text("Menu Bar")
        }
    }
}
