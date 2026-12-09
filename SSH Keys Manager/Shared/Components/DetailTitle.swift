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

/// Shared modal sheet header (phase 4 task 8, Rex-style chrome): a white
/// symbol in a rounded-square chip at the leading edge (owner review round 3:
/// Rex uses a white outline glyph, not accent; round 11 briefly moved the
/// chip to the trailing edge on a misread of the owner's "+" remark —
/// REVERTED to leading by the owner's round-12 correction), a bold title on
/// the semantic title scale (round-4 owner verdict: `.title2.weight(.bold)`
/// — measured 17pt font / 20.5pt line; round 3's `.title` at 20pt font was
/// judged a touch large), and a gray secondary subtitle below. Owns the
/// header band's padding; sheets separate it from the content band with a
/// system Divider.
struct SheetHeader: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title2.weight(.bold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
