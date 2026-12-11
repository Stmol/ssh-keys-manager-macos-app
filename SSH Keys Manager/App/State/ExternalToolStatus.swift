import Foundation

enum ExternalToolStatus: Sendable {
    case available(String)
    case missing(String)
    case notExecutable(String)
    case invalidBinary(String)

    nonisolated var path: String {
        switch self {
        case .available(let path), .missing(let path), .notExecutable(let path), .invalidBinary(let path):
            path
        }
    }

    nonisolated var isAvailable: Bool {
        if case .available = self {
            return true
        }

        return false
    }

    nonisolated var title: String {
        switch self {
        case .available:
            "Found"
        case .missing:
            "Missing"
        case .notExecutable:
            "Not executable"
        case .invalidBinary:
            "Invalid binary"
        }
    }

    nonisolated var warningMessage: String? {
        switch self {
        case .available:
            nil
        case .missing(let path):
            "ssh-keygen was not found at \(ExternalToolPath.displayPath(for: path)). Choose the binary in Settings to enable key generation and passphrase changes."
        case .notExecutable(let path):
            "ssh-keygen at \(ExternalToolPath.displayPath(for: path)) is not executable. Choose a valid binary in Settings."
        case .invalidBinary(let path):
            "The file at \(ExternalToolPath.displayPath(for: path)) does not behave like ssh-keygen. Choose the real ssh-keygen binary in Settings."
        }
    }
}
