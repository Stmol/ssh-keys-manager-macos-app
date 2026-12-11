import SwiftUI

enum AppNotificationKind {
    case success
    case warning
    case danger

    var systemImage: String {
        switch self {
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .danger:
            return "xmark.circle.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .success:
            return .green
        case .warning:
            return .orange
        case .danger:
            return .red
        }
    }

    var accessibilityName: String {
        switch self {
        case .success:
            return "Success"
        case .warning:
            return "Warning"
        case .danger:
            return "Error"
        }
    }
}
