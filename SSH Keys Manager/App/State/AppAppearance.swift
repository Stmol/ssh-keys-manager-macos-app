import AppKit

enum AppAppearance: String, CaseIterable {
    case system
    case light
    case dark

    var title: String {
        switch self {
        case .system:
            L10n.text("System Default")
        case .light:
            L10n.text("Light")
        case .dark:
            L10n.text("Dark")
        }
    }

    @MainActor
    func apply() {
        NSApp.appearance = switch self {
        case .system:
            nil
        case .light:
            NSAppearance(named: .aqua)
        case .dark:
            NSAppearance(named: .darkAqua)
        }
    }
}
