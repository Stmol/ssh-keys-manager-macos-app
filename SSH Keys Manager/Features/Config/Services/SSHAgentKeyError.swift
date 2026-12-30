import Foundation

nonisolated enum SSHAgentKeyError: LocalizedError, Equatable {
    case publicKeyFileConflict(String)

    var errorDescription: String? {
        switch self {
        case .publicKeyFileConflict(let path):
            "\(path) already exists and holds a different key. Move or delete it, then save again."
        }
    }
}
