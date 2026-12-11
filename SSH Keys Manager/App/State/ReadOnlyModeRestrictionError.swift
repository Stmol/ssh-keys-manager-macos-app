import Foundation

enum ReadOnlyModeRestrictionError: LocalizedError, Equatable {
    case unavailable

    var notificationMessage: String {
        "Operation is unavailable."
    }

    var errorDescription: String? {
        "Operation is unavailable. Exit Read-only mode to perform it."
    }
}
