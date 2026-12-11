import Observation
import SwiftUI

/// Full-width hairline between the rows of a form capsule. `columns` must
/// match the capsule's row cell count so the line spans the capsule width.
struct AppFormCapsuleDivider: View {
    var columns: Int = 2

    var body: some View {
        GridRow {
            Divider()
                .gridCellColumns(columns)
        }
    }
}
