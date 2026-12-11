import SwiftUI

struct AppNotification: Identifiable, Equatable {
    let id: UUID
    let message: String
    let kind: AppNotificationKind

    init(id: UUID = UUID(), message: String, kind: AppNotificationKind) {
        self.id = id
        self.message = message
        self.kind = kind
    }
}
