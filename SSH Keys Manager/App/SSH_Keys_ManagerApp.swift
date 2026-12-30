//
//  SSH_Keys_ManagerApp.swift
//  SSH Keys Manager
//
//  Created by Stmol on 22.04.2026.
import AppKit
import SwiftUI

@main
struct SSH_Keys_ManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // Single-window app (owner decision, phase 6 round 2): the main
        // window uses the single-window Window scene, so only one instance
        // can ever exist — openWindow-style creation is impossible, Dock
        // reopens focus the existing window, and macOS window restoration
        // cannot duplicate it (a WindowGroup restored three stale windows
        // at launch in the round-2 probe). The id "AppWindow" is retained
        // so the existing NSWindow frame autosave key ("...AppWindow-1")
        // keeps restoring users' window frame.
        Window("SSH Keys Manager", id: "AppWindow") {
            ContentView(model: model)
                .environment(\.locale, L10n.locale)
                .onAppear {
                    appDelegate.configureStatusItem(model: model)
                }
        }
        // The owner's startup guarantee (phase 6 round 3): the main window
        // — with the full toolbar — is visible at EVERY app start. The
        // default launch behavior is .automatic, which under macOS state
        // restoration (NSQuitAlwaysKeepsWindows) recreates only the
        // windows that were open at quit: a quit with the main window
        // closed, or a launch killed mid-restoration (which wedges the
        // window server's pending restore), left the relaunched app with
        // no main window at all — measured live. .presented makes the
        // scene open its window at launch unconditionally; the app
        // delegate's `guaranteeWindowsAtLaunch()` pass backs it up for the
        // wedged-restore case.
        .defaultLaunchBehavior(.presented)
        // No `.defaultSize` here: it is a WindowGroup modifier and is ignored
        // by the single-window Window scene (measured: the window sized to
        // the content's ideal 1225x1078 instead). The app delegate owns the
        // startup size explicitly — see `configureMainWindow`.
        .commands {
            SettingsCommands()
            KeysMenuCommands(model: model)
            ConfigMenuCommands(model: model)
            TabCommands(model: model)
        }
        .onChange(of: ReadOnlyMenuValidation(model: model), initial: true) {
            ReadOnlyMenuValidation.scheduleRefresh()
        }
        .onChange(of: model.appAppearance) {
            model.appAppearance.apply()
        }

        Window(SettingsView.windowTitle, id: SettingsView.windowID) {
            SettingsView(model: model)
                .environment(\.locale, L10n.locale)
        }
        // The settings window is menu-opened only (owner decision, phase 6
        // round 3): .suppressed is the documented opt-out of macOS state
        // restoration resurrecting the window at launch. On this OS the
        // window server still snapshots and reopens it (measured live, and
        // `.isRestorable = false` does not stop it either), so the app
        // delegate's launch pass removes the resurrected window — see
        // `guaranteeWindowsAtLaunch()`; the modifier stays as the declared
        // intent for OS versions that honor it.
        .defaultLaunchBehavior(.suppressed)
    }
}
