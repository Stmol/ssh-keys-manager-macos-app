import SwiftUI

/// Wrap at character boundaries so long Base64 runs never gain visual hyphens.
struct SSHPublicKeyField: NSViewRepresentable {
    let line: String

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: line)
        field.font = .monospacedSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .body).pointSize, weight: .regular)
        field.lineBreakMode = .byCharWrapping
        field.lineBreakStrategy = []
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        if field.stringValue != line {
            field.stringValue = line
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView field: NSTextField, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let size = field.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height)
    }
}
