import SwiftUI

struct MenuBarSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            HStack {
                SettingsRowLabel(
                    title: L10n.text("Show app icon"),
                    description: L10n.text("Choose where the app icon appears. In Menu bar only, minimizing the main window hides it.")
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
