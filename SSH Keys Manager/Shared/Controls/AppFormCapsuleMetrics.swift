import Observation
import SwiftUI

enum AppFormCapsuleMetrics {
    /// Canonical grouped-container radius: measured from the native group
    /// container on this OS (GroupBox — the System Settings inset-group
    /// style): the corner arc reads 17-18px at 2x under the same
    /// AA-threshold method that reads the native field's 5pt radius as
    /// 9-10px, i.e. the native 10pt group radius. No invented value.
    static let cornerRadius: CGFloat = 10
    /// Inner padding of the capsule around its rows.
    static let innerPadding: CGFloat = 12
    /// Vertical spacing between rows (and around the hairline Dividers).
    static let rowSpacing: CGFloat = 10
    /// Small fixed spacing between a row's leading label and its input
    /// (owner round 6/7: no big label column — the label leads the input).
    static let labelSpacing: CGFloat = 8
}
