import SwiftUI

struct InfoCard<Content: View>: View {
    let spacing: CGFloat
    let padding: CGFloat
    @ViewBuilder let content: Content

    init(
        spacing: CGFloat = 16,
        padding: CGFloat = 18,
        @ViewBuilder content: () -> Content
    ) {
        self.spacing = spacing
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(.quaternary)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}
