import SwiftUI

/// Shared modal-sheet chrome: the `SheetHeader`, hairline dividers, the
/// content band, and the standard footer — progress indicator, Cancel
/// (Esc / .cancelAction), and the confirm button. The caller keeps its
/// own content and validation (`canConfirm`) and supplies the
/// `AsyncActionController` that drives the busy state; the scaffold owns
/// layout, the disabled-while-performing gate, and controller
/// cancellation on disappear.
///
/// Confirm actions default to the sheet's default action (Return); sheets
/// hosting a multi-line editor that consumes bare Return pass
/// `confirmUsesCommandReturn: true` to move the shortcut to ⌘↩.
struct AppSheetScaffold<Content: View>: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let subtitle: String
    let systemImage: String
    let width: CGFloat
    let confirmTitle: String
    var confirmSystemImage: String? = nil
    var confirmTone: AppButtonTone = .primary
    /// With `tone: .destructive`: keep the destructive role but render as a
    /// normal default button (the deliberate-action pattern).
    var confirmDeliberate = false
    var confirmUsesCommandReturn = false
    var canConfirm = true
    let controller: AsyncActionController
    let onConfirm: () -> Void
    /// The built content band, not an escaping builder closure.
    @ViewBuilder let content: Content

    init(
        title: String,
        subtitle: String,
        systemImage: String,
        width: CGFloat,
        confirmTitle: String,
        confirmSystemImage: String? = nil,
        confirmTone: AppButtonTone = .primary,
        confirmDeliberate: Bool = false,
        confirmUsesCommandReturn: Bool = false,
        canConfirm: Bool = true,
        controller: AsyncActionController,
        onConfirm: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.width = width
        self.confirmTitle = confirmTitle
        self.confirmSystemImage = confirmSystemImage
        self.confirmTone = confirmTone
        self.confirmDeliberate = confirmDeliberate
        self.confirmUsesCommandReturn = confirmUsesCommandReturn
        self.canConfirm = canConfirm
        self.controller = controller
        self.onConfirm = onConfirm
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: title,
                subtitle: subtitle,
                systemImage: systemImage
            )

            Divider()

            content

            Divider()

            HStack {
                if controller.isPerforming {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer()

                AppButton(L10n.text("Cancel"), action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)
                    .disabled(controller.isPerforming)

                AppButton(
                    confirmTitle,
                    systemImage: confirmSystemImage,
                    tone: confirmTone,
                    deliberate: confirmDeliberate,
                    action: onConfirm
                )
                .keyboardShortcut(confirmShortcut)
                .disabled(!canConfirm || controller.isPerforming)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: width)
        .disabled(controller.isPerforming)
        .onDisappear {
            controller.cancel()
        }
    }

    private var confirmShortcut: KeyboardShortcut {
        confirmUsesCommandReturn
            ? KeyboardShortcut(.return, modifiers: .command)
            : .defaultAction
    }
}
