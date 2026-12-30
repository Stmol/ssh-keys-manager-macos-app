import SwiftUI

struct AppNotification: Identifiable, Equatable {
    private enum Message: Equatable {
        case localized(LocalizedStringResource)
        case configReloadFailure(after: LocalizedStringResource)
    }

    let id: UUID
    private let content: Message
    var message: String { message(using: .shared) }

    func message(using localization: L10n) -> String {
        switch content {
        case .localized(let resource):
            localization.resolve(resource)
        case .configReloadFailure(let operation):
            localization.resolve("\(localization.resolve(operation)), but the list couldn’t reload. Choose Refresh Config to try again.")
        }
    }

    let kind: AppNotificationKind
    /// A fixed display time keeps running even while the pointer is over the banner.
    let fixedDuration: Duration?

    init(id: UUID = UUID(), localizedMessage: LocalizedStringResource, kind: AppNotificationKind, fixedDuration: Duration? = nil) {
        self.id = id
        self.content = .localized(localizedMessage)
        self.kind = kind
        self.fixedDuration = fixedDuration
    }

    init(configReloadFailureAfter operation: LocalizedStringResource) {
        id = UUID()
        content = .configReloadFailure(after: operation)
        kind = .warning
        fixedDuration = nil
    }
}
