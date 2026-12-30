import AppKit
import SwiftUI

struct SettingsFooterAttribution: View {
    /// Compile-time-known URL; a single auditable unwrap instead of one in body.
    private static let authorURL = URL(string: "https://github.com/Stmol")!

    @State private var heartScale: CGFloat = 1
    @State private var isLinkHovered = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("Vibecoded with ")

            Image(systemName: "heart.fill")
                .foregroundStyle(.pink)
                .scaleEffect(heartScale)
                .padding(.horizontal, 2)

            Text(" by ")

            Link(destination: Self.authorURL) { Text(verbatim: "Stmol") }
                .underline()
                .foregroundStyle(.tint)
                .onHover { hovering in
                    guard hovering != isLinkHovered else {
                        return
                    }

                    isLinkHovered = hovering

                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }

            Text(" and AI. Free & Open Source.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .onAppear {
            animateHeartBeat()
        }
    }

    /// A single beat when the footer appears — the heart grows slightly and
    /// settles back — skipped entirely when the user reduced motion.
    private func animateHeartBeat() {
        guard !reduceMotion else {
            return
        }

        withAnimation(.easeInOut(duration: 0.18)) {
            heartScale = 1.18
        } completion: {
            withAnimation(.easeInOut(duration: 0.2)) {
                heartScale = 1
            }
        }
    }
}
