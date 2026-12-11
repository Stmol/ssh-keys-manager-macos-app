import Observation
import SwiftUI

/// Inline validation copy shown adjacent to its field (phase 4, task 4).
/// One component so every sheet error uses the system destructive color.
struct FormErrorText: View {
    let message: String

    var body: some View {
        Text(message)
            .appSheetSupportingText()
            .foregroundStyle(.red)
    }
}
