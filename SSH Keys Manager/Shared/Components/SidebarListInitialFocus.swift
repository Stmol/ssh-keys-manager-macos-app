import SwiftUI

/// Gives the sidebar list the window's INITIAL focus so the pinned
/// search field does not become the first responder at launch (the
/// search field is the first focusable text input in the sidebar, so
/// AppKit hands it the initial first responder without this). With the
/// modifier, keyboard focus (arrow-key selection) starts on the list —
/// the macOS expectation that the content list is the primary control —
/// and the search field keeps its normal behavior once the user
/// focuses it. One modifier, one path: both tabs' lists apply the same
/// treatment.
struct SidebarListInitialFocus: ViewModifier {
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .onAppear {
                // One run-loop hop after appear: the window assigns its
                // initial first responder while becoming key, and the
                // focus request must land after that assignment to win.
                DispatchQueue.main.async { isFocused = true }
            }
    }
}

extension View {
    /// See `SidebarListInitialFocus`.
    func sidebarListInitialFocus() -> some View {
        modifier(SidebarListInitialFocus())
    }
}
