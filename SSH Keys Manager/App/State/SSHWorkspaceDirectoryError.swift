import Foundation

enum SSHWorkspaceDirectoryError: LocalizedError, Equatable {
    case directoryMissing(String)
    case notDirectory(String)
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .directoryMissing(let path):
            return L10n.text("The SSH workspace directory does not exist: \(path)")
        case .notDirectory(let path):
            return L10n.text("The SSH workspace path is not a directory: \(path)")
        case .unreadable(let path):
            return L10n.text("The SSH workspace directory is not readable: \(path)")
        }
    }
}
