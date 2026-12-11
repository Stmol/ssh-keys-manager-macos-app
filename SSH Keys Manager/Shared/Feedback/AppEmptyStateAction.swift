import SwiftUI

struct AppEmptyStateAction {
    let title: String
    let systemImage: String?
    /// Carried through to the rendered button's `.disabled` state: an
    /// empty-state call to action that the current mode forbids (e.g. the
    /// config area's "Add Host Entry…" in read-only mode) stays visible
    /// but disabled — disabled, not hidden, like every other entry point.
    let isEnabled: Bool
    let action: () -> Void

    init(
        title: String,
        systemImage: String? = nil,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isEnabled = isEnabled
        self.action = action
    }
}
