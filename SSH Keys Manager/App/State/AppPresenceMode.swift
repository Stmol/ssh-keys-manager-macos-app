import Foundation

/// The single source of truth for where the app is visible while it runs.
/// Exactly one of the three modes is active at any time; the presence
/// coordinator is the only code that maps a mode to an activation policy
/// and a menu bar extra.
enum AppPresenceMode: String, CaseIterable, Identifiable, Sendable {
    /// A regular app: Dock icon, no menu bar extra.
    case dockOnly
    /// An accessory app: no Dock icon, a menu bar extra instead.
    case menuBarOnly
    /// A regular app with an additional menu bar extra.
    case dockAndMenuBar

    nonisolated static let `default`: Self = .dockAndMenuBar

    nonisolated var id: Self { self }

    var title: String {
        switch self {
        case .dockOnly:
            L10n.text("Dock only")
        case .menuBarOnly:
            L10n.text("Menu bar only")
        case .dockAndMenuBar:
            L10n.text("Dock and menu bar")
        }
    }

    /// Whether the app's Dock icon is shown (NSApplication activation
    /// policy .regular). Owned by the presence coordinator.
    var showsDockIcon: Bool {
        self != .menuBarOnly
    }

    /// Whether the menu bar extra is shown. Owned by the presence
    /// coordinator.
    var showsMenuBarExtra: Bool {
        self != .dockOnly
    }

    var settingsDescription: String {
        switch self {
        case .dockOnly:
            L10n.text("The app shows its icon in the Dock. Minimizing sends the window to the Dock. Closing it keeps the app running.")
        case .menuBarOnly:
            L10n.text("The app lives in the menu bar without a Dock icon. Closing or minimizing the main window hides it. The app keeps running.")
        case .dockAndMenuBar:
            L10n.text("The app shows its icon in the Dock and the menu bar. Minimizing sends the window to the Dock. Closing it keeps the app running.")
        }
    }
}
