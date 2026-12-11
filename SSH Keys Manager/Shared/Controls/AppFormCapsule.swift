import Observation
import SwiftUI

/// ONE shared rounded capsule per form/section (phase 4, task 9, rounds 7-8,
/// Rex grouping): every field row of the section sits inside a single
/// rounded container with hairline `Divider`s between rows. The fill and
/// radius are the native grouped container's (`.quinary` — measured
/// pixel-identical to the native GroupBox fill; 10pt radius), so
/// light/dark/increased-contrast adapt. Rows are `GridRow`s: the Grid's
/// first column sizes itself to the LONGEST label on the capsule, so every
/// input starts at the same leading x (round 8 — no "staircase"; the column
/// is content-sized, never a fixed width, and grows with Dynamic Type).
/// Hints and errors render BELOW the capsule, full width from its left
/// edge. Rows center vertically by default; a capsule whose input is a
/// TALL control (e.g. the multi-line comment textarea, round 10) passes
/// `.top` so the label pins to the input's first line instead of its
/// vertical middle.
struct AppFormCapsule<Content: View>: View {
    /// The built content, not an escaping builder closure: the synthesized
    /// init still accepts a @ViewBuilder trailing closure, and storing the
    /// result avoids re-running the builder on every body evaluation.
    @ViewBuilder let content: Content
    let verticalAlignment: VerticalAlignment

    init(
        verticalAlignment: VerticalAlignment = .center,
        @ViewBuilder content: () -> Content
    ) {
        self.verticalAlignment = verticalAlignment
        self.content = content()
    }

    var body: some View {
        Grid(
            alignment: Alignment(horizontal: .leading, vertical: verticalAlignment),
            horizontalSpacing: AppFormCapsuleMetrics.labelSpacing,
            verticalSpacing: AppFormCapsuleMetrics.rowSpacing
        ) {
            content
        }
        .padding(AppFormCapsuleMetrics.innerPadding)
        .background(
            .quinary,
            in: .rect(cornerRadius: AppFormCapsuleMetrics.cornerRadius)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
