import AppKit

enum AppAppearance: String {
    case system
    case light
    case dark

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
