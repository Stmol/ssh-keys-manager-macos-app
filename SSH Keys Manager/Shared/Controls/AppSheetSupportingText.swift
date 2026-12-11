import Observation
import SwiftUI

/// Body-scale supporting text on sheets (formerly in SectionHeader.swift):
/// fixed vertical size so multiline copy never truncates.
private struct AppSheetSupportingTextModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    func appSheetSupportingText() -> some View {
        modifier(AppSheetSupportingTextModifier())
    }
}
