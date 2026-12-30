import AppKit

/// Track the inputs to the menu commands at the scene level, even when the
/// main window is closed. SwiftUI keeps the last evaluation of closed menus.
struct ReadOnlyMenuValidation: Equatable {
    private let locale: Locale
    private let isReadOnly: Bool
    private let hasActiveSheet: Bool
    private let isConfigFileMissing: Bool
    private let selectedKey: SSHKeyItem?
    private let hasSelectedConfigEntry: Bool

    init(model: AppModel) {
        locale = L10n.locale
        isReadOnly = model.isReadOnlyModeEnabled
        hasActiveSheet = model.hasActiveSheet
        isConfigFileMissing = model.isConfigFileMissing
        selectedKey = model.selectedKey
        hasSelectedConfigEntry = model.hasSelectedConfigEntry
    }

    static func scheduleRefresh() {
        // Let SwiftUI finish updating Commands and leave menu tracking first.
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated {
                if let mainMenu = NSApp.mainMenu {
                    refreshCommands(in: mainMenu)
                }
            }
        }
    }

    static func refreshCommands(in mainMenu: NSMenu) {
        // Only Keys and Config declare an always-enabled ⌘R (Refresh).
        // Unlike ⌘N, it survives read-only mode and sheet presentation.
        // NSMenu.update() validates existing items without rebuilding them.
        for menu in mainMenu.items.compactMap(\.submenu) {
            guard menu.items.contains(where: {
                $0.keyEquivalent == "r" && $0.keyEquivalentModifierMask == .command
            }) else { continue }
            menu.delegate?.menuNeedsUpdate?(menu)
        }
    }
}
