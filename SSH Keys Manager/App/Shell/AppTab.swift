import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case keys
    case config

    var id: Self { self }

    var title: String {
        switch self {
        case .keys:
            L10n.text("Keys")
        case .config:
            L10n.text("Config")
        }
    }

    var systemImage: String {
        switch self {
        case .keys:
            "key.horizontal"
        case .config:
            "doc.text.magnifyingglass"
        }
    }

    var windowTitle: String {
        switch self {
        case .keys:
            L10n.text("SSH Keys")
        case .config:
            L10n.text("SSH Config")
        }
    }

    var keyboardShortcut: KeyEquivalent {
        switch self {
        case .keys:
            "1"
        case .config:
            "2"
        }
    }
}
