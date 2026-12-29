import SwiftUI

/// Keep the request alive through initial loading, then consume it once per
/// tab visit. Filtering can remove and recreate the list while typing.
struct SidebarListInitialFocus<Content: View>: View {
    @Binding var searchText: String
    let placeholder: String
    let listIsVisible: Bool
    @ViewBuilder let content: (FocusState<Bool>.Binding) -> Content

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.appearsActive) private var appearsActive
    @FocusState private var isFocused: Bool
    @State private var needsFocus = true

    private struct FocusContext: Equatable {
        let isEnabled: Bool
        let appearsActive: Bool
        let listIsVisible: Bool
        let searchText: String
    }

    var body: some View {
        let context = FocusContext(
            isEnabled: isEnabled,
            appearsActive: appearsActive,
            listIsVisible: listIsVisible,
            searchText: searchText
        )
        SidebarSearchField(text: $searchText, placeholder: placeholder)
            // AppKit can focus the field automatically at startup. Only an
            // explicit press should cancel a pending request before typing.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0).onChanged { _ in needsFocus = false },
                isEnabled: isEnabled && needsFocus
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

        content($isFocused)
            .onChange(of: context, initial: true) { previous, current in
                guard current.isEnabled else {
                    needsFocus = true
                    isFocused = false
                    return
                }

                // An edit can also make the first matching row appear in this update.
                if previous.searchText != current.searchText || (previous.appearsActive && !current.appearsActive) {
                    needsFocus = false
                }
                guard needsFocus, current.appearsActive, current.listIsVisible else { return }
                needsFocus = false
                isFocused = true
            }
    }
}
