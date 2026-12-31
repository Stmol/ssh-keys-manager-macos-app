import Foundation

nonisolated enum SSHAgentKeyError: LocalizedError, Equatable {
    case publicKeyFileConflict(String)
    case unsafePublicKeyFolder(String)

    var errorDescription: String? {
        switch self {
        case .publicKeyFileConflict(let path):
            L10n.text("\(path) already exists and holds a different key. Move or delete it, then save again.")
        case .unsafePublicKeyFolder(let path):
            L10n.text("\(path) must be a normal folder, not a link or a file. Move or delete it, then save again.")
        }
    }
}
