import SwiftUI

struct AppSidebarToolbar: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.selectedTab {
        case .keys:
            keysActions
        case .config:
            configActions
        }
    }
}
