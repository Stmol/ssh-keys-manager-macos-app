import SwiftUI

struct DetailTitle: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.largeTitle.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Shared modal sheet header (phase 4 task 8, Rex-style chrome): the bold
/// title on the semantic title scale (round-4 owner verdict:
/// `.title2.weight(.bold)` — measured 17pt font / 20.5pt line; round 3's
/// `.title` at 20pt font was judged a touch large) with a gray secondary
/// subtitle below, at the LEADING edge; a white symbol in a rounded-square
/// chip (owner review round 3: Rex uses a white outline glyph, not accent)
/// pinned to the TRAILING edge of the band (round 11 owner decision — the
/// chip moved from the leading edge; its size, fill, and glyph are
/// unchanged). Owns the header band's padding — the same 24pt insets as the
/// content band, so the chip's trailing edge lands on the capsule rows'
/// outer trailing edge; sheets separate it from the content band with a
/// system Divider.
struct SheetHeader: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title2.weight(.bold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
