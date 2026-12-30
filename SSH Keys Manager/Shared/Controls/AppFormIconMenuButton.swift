import Observation
import SwiftUI

/// Icon-only menu button (e.g. the IdentityFile key-picker chip in property
/// rows). The label carries a ≥28pt minimum frame so the whole chip area is
/// the hit target — the frame must wrap the label *inside* the menu label,
/// otherwise it only reserves layout space and the tappable area stays
/// glyph-sized (HIG L3; the desktop hit-target default, 02-design-system
/// §3).
struct AppFormIconMenuButton<SelectionValue: Hashable>: View {
    let leadingSystemImage: String
    let sections: [AppFormMenuSection<SelectionValue>]
    let label: String
    let selectionDescription: String?
    let onSelect: (SelectionValue) -> Void

    var body: some View {
        Menu {
            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { item in
                        Button(item.title) {
                            onSelect(item.value)
                        }
                    }
                } header: {
                    if let title = section.title {
                        Text(title)
                    }
                }
            }
        } label: {
            Label(label, systemImage: leadingSystemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: AppControlMetrics.controlMinHit, minHeight: AppControlMetrics.controlMinHit)
        }
        .help(selectionDescription ?? label)
        .accessibilityLabel(label)
        .accessibilityValue(selectionDescription ?? "")
    }
}
