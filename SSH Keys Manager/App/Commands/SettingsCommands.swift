import AppKit
import SwiftUI

/// The SwiftUI Settings scene creates a fixed-size window whose style mask the
/// scene reasserts (windowResizability and content size caps are ignored), so
/// the settings window is a standard Window scene opened through the App menu's
/// Settings item; the app delegate caps its width, persists its frame, and
/// sizes a fresh window to about two thirds of the form content height.
struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // Capture the scene-opener at menu-bar build time (Commands bodies
        // evaluate at launch, before any window appears — including a
        // launch where restoration delivers no main window, in which the
        // scene graph's onAppear hooks never run). See AppScenePresenter.
        AppScenePresenter.shared.install(openWindow)

        return CommandGroup(replacing: .appSettings) {
            Button(L10n.text("Settings…")) {
                AppScenePresenter.shared.presentSettings()
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}
