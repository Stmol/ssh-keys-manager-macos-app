import Observation
import SwiftUI

/// Shared field-hint copy shown under an input (phase 4, task 8 round 3):
/// caption-scale, secondary color. One component so every hint on every
/// sheet renders identically; call sites may add modifiers such as
/// `lineLimit` on top.
struct FormHintText: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}
