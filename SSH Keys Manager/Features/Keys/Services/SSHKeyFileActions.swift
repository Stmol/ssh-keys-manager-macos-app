import AppKit
import Foundation

protocol SSHKeyActionHandling {
    func reveal(_ key: SSHKeyItem)
    func reveal(fileAtPath path: String)
    func openDirectory(atPath path: String)
    func copyToPasteboard(_ contents: String) -> Bool
    func copySensitiveToPasteboard(_ contents: String, clearAfter seconds: TimeInterval) -> Bool
}

protocol KeyPasteboard: AnyObject {
    var changeCount: Int { get }
    @discardableResult func clearContents() -> Int
    func setString(_ string: String, forType type: NSPasteboard.PasteboardType) -> Bool
}

extension NSPasteboard: KeyPasteboard {}

final class SSHKeyFileActions: SSHKeyActionHandling {
    private let pasteboard: any KeyPasteboard
    private let workspace: NSWorkspace
    private var pendingClear: Task<Void, Never>?

    init(
        pasteboard: any KeyPasteboard = NSPasteboard.general,
        workspace: NSWorkspace = .shared
    ) {
        self.pasteboard = pasteboard
        self.workspace = workspace
    }

    func reveal(_ key: SSHKeyItem) {
        let urls = [
            key.privateKeyPath,
            key.publicKeyPath
        ].compactMap { path in
            path.map { URL(filePath: $0) }
        }

        workspace.activateFileViewerSelecting(urls)
    }

    func reveal(fileAtPath path: String) {
        let resolvedPath = (path as NSString).expandingTildeInPath
        workspace.activateFileViewerSelecting([URL(filePath: resolvedPath)])
    }

    func openDirectory(atPath path: String) {
        let resolvedPath = (path as NSString).expandingTildeInPath
        workspace.open(URL(filePath: resolvedPath, directoryHint: .isDirectory))
    }

    func copyToPasteboard(_ contents: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(contents, forType: .string)
    }

    func copySensitiveToPasteboard(_ contents: String, clearAfter seconds: TimeInterval) -> Bool {
        pendingClear?.cancel()
        pendingClear = nil

        // A later changeCount could already belong to another app.
        let copiedChangeCount = pasteboard.clearContents()
        guard pasteboard.setString(contents, forType: .string) else {
            return false
        }

        guard seconds > 0 else {
            return true
        }

        // Keep the clear alive even if the file actions instance goes away.
        pendingClear = Task { [weak self, pasteboard] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else {
                return
            }

            if pasteboard.changeCount == copiedChangeCount {
                pasteboard.clearContents()
            }

            self?.pendingClear = nil
        }
        return true
    }
}

enum SSHKeyFileActionError: LocalizedError {
    case missingPrivateKey
    case missingPublicKey

    var errorDescription: String? {
        switch self {
        case .missingPrivateKey:
            return L10n.text("This key has no private key file.")
        case .missingPublicKey:
            return L10n.text("This key has no public key file.")
        }
    }
}
