import SwiftUI

struct AppEmptyStateContent {
    let title: String
    let message: String
    let systemImage: String
    let primaryAction: AppEmptyStateAction?

    init(
        title: String,
        message: String,
        systemImage: String,
        primaryAction: AppEmptyStateAction? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.primaryAction = primaryAction
    }
}
