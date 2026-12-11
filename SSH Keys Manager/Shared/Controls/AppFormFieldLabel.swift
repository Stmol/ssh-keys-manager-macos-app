import Observation
import SwiftUI

/// Persistent label naming a form field (phase 4, audit M1; round 6: body
/// scale, 13pt — the Xcode form-row label size, measured against
/// .subheadline's 11pt, .callout's 12pt, .headline's 13pt-semibold).
/// Placeholder text vanishes on typing, so every field also carries a visible
/// label naming it.
struct AppFormFieldLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.body)
    }
}
