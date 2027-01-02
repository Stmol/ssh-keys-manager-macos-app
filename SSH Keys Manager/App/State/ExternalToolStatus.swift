import Foundation

enum ExternalToolStatus: Sendable {
    case available(String, keyTypes: [SSHKeyGenerationType]? = nil)
    case missing(String)
    case notExecutable(String)
    case invalidBinary(String)

    nonisolated var path: String {
        switch self {
        case .available(let path, _), .missing(let path), .notExecutable(let path), .invalidBinary(let path):
            path
        }
    }

    nonisolated var keyTypes: [SSHKeyGenerationType]? {
        guard case .available(_, let types) = self else { return nil }
        return types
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
            L10n.text("Found")
        case .missing:
            L10n.text("Missing")
        case .notExecutable:
            L10n.text("Not executable")
        case .invalidBinary:
            L10n.text("Invalid binary")
        }
    }

    nonisolated var warningMessage: String? {
        warningMessage(using: .shared)
    }

    nonisolated func warningMessage(using localization: L10n) -> String? {
        switch self {
        case .available:
            nil
        case .missing(let path):
            localization.resolve("ssh-keygen was not found at \(ExternalToolPath.displayPath(for: path)). Choose the binary in Settings to enable key generation and passphrase changes.")
        case .notExecutable(let path):
            localization.resolve("ssh-keygen at \(ExternalToolPath.displayPath(for: path)) is not executable. Choose a valid binary in Settings.")
        case .invalidBinary(let path):
            localization.resolve("The file at \(ExternalToolPath.displayPath(for: path)) does not behave like ssh-keygen. Choose the real ssh-keygen binary in Settings.")
        }
    }
}
