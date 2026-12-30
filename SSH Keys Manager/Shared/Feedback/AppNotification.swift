import SwiftUI

struct AppNotification: Identifiable, Equatable {
    private enum Message: Equatable {
        case verbatim(String)
        case localized(LocalizedStringResource)
    }

    let id: UUID
    private let content: Message
    var message: String {
        switch content {
        case .verbatim(let text): text
        case .localized(let resource): L10n.text(resource)
        }
    }
    let kind: AppNotificationKind
    /// A fixed display time keeps running even while the pointer is over the banner.
    let fixedDuration: Duration?

    init(id: UUID = UUID(), message: String, kind: AppNotificationKind, fixedDuration: Duration? = nil) {
        self.id = id
        self.content = .verbatim(message)
        self.kind = kind
        self.fixedDuration = fixedDuration
    }

    init(id: UUID = UUID(), localizedMessage: LocalizedStringResource, kind: AppNotificationKind, fixedDuration: Duration? = nil) {
        self.id = id
        self.content = .localized(localizedMessage)
        self.kind = kind
        self.fixedDuration = fixedDuration
    }
}
