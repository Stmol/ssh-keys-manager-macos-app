import SwiftUI

struct AppNotification: Identifiable, Equatable {
    let id: UUID
    let message: String
    let kind: AppNotificationKind
    /// A fixed display time keeps running even while the pointer is over the banner.
    let fixedDuration: Duration?

    init(id: UUID = UUID(), message: String, kind: AppNotificationKind, fixedDuration: Duration? = nil) {
        self.id = id
        self.message = message
        self.kind = kind
        self.fixedDuration = fixedDuration
    }
}
