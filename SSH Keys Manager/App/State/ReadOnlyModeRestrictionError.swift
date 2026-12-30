import Foundation

enum ReadOnlyModeRestrictionError: LocalizedError, Equatable {
    case unavailable

    var notificationMessage: LocalizedStringResource {
        "Operation is unavailable."
    }

    var errorDescription: String? {
        L10n.text("Operation is unavailable. Exit Read-only mode to perform it.")
    }
}
