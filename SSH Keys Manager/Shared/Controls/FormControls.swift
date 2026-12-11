import Observation
import SwiftUI

/// Borderless icon button with an enforced ≥28pt hit frame (HIG L3 raised
/// it from the old 20pt hard minimum to the desktop default,
/// 02-design-system §3): the frame must wrap the label *inside* the
/// button, otherwise it only reserves layout space and the tappable area
/// stays glyph-sized (audit C3).
struct AppFormPlainIconButton: View {
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(help ?? systemImage, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: AppControlMetrics.controlMinHit, minHeight: AppControlMetrics.controlMinHit)
        }
        .buttonStyle(.borderless)
        .help(help ?? "")
    }
}
