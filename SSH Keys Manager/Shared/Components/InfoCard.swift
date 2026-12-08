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
            SecondarySurfaceBackground(cornerRadius: 16)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}

struct SecondarySurfaceBackground: View {
    let cornerRadius: CGFloat?

    init(cornerRadius: CGFloat? = nil) {
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        Group {
            if let cornerRadius {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.quaternary)
            } else {
                Rectangle()
                    .fill(.quaternary)
            }
        }
    }
}
