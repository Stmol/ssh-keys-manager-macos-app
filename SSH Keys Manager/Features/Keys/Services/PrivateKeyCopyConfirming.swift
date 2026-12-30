import AppKit
import Foundation

@MainActor
protocol PrivateKeyCopyConfirming: AnyObject {
    var suppressConfirmationUntilAppRestarts: Bool { get }

    func confirmCopy(keyName: String) -> Bool
}

@MainActor
extension PrivateKeyCopyConfirming {
    var suppressConfirmationUntilAppRestarts: Bool {
        false
    }
}

@MainActor
final class NSAlertPrivateKeyCopyConfirmer: PrivateKeyCopyConfirming {
    private(set) var suppressConfirmationUntilAppRestarts = false

    nonisolated init() {}

    func confirmCopy(keyName: String) -> Bool {
        suppressConfirmationUntilAppRestarts = false

        // A status menu action can arrive while another app is active.
        // The alert works in both presence policies.
        if !NSApp.isActive {
            NSApp.activate()
        }

        let alert = Self.makeAlert(keyName: keyName, cancelTitle: L10n.text("Cancel"))
        let didConfirm = alert.runModal() == .alertFirstButtonReturn
        suppressConfirmationUntilAppRestarts = didConfirm && alert.suppressionButton?.state == .on

        return didConfirm
    }

    static func makeAlert(keyName: String, cancelTitle: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = L10n.text("Copy private key to clipboard?")
        alert.informativeText = L10n.text("\(keyName) will be placed in the system clipboard. Any app with clipboard access can read it.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.text("Copy"))
        // AppKit may not recognize the cancel title when the app overrides the system language.
        let cancel = alert.addButton(withTitle: cancelTitle)
        cancel.keyEquivalent = "\u{1B}"
        cancel.keyEquivalentModifierMask = []
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = L10n.text("Don't ask again until app restarts")
        return alert
    }
}
