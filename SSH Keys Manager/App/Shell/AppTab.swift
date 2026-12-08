import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case keys
    case config

    var id: Self { self }

    var title: String {
        switch self {
        case .keys:
            "Keys"
        case .config:
            "Config"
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

    var accessibilityLabel: String {
        "\(title) tab"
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
