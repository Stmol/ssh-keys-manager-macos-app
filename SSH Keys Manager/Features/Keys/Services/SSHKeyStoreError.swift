import CryptoKit
import Darwin
import Foundation

enum SSHKeyStoreError: LocalizedError {
    nonisolated enum FailureReason: Sendable {
        case output(String)
        case underlying(any Error)
        case expectedRegularFile

        func message(using localization: L10n) -> String {
            switch self {
            case .output(let output):
                output
            case .underlying(let error as ProcessRunnerError):
                error.message(using: localization)
            case .underlying(let error):
                error.localizedDescription
            case .expectedRegularFile:
                localization.resolve("Expected a new regular key file.")
            }
        }
    }

    case commentRequiresPublicKey
    case emptyKeyName
    case invalidPublicKey
    case invalidKeyName
    case keyFileMissing(String)
    case keyNameAlreadyExists(String)
    case keyGenerationFailed(FailureReason)
    case unavailableKeyType
    case passphraseChangeRequiresPrivateKey
    case passphraseChangeFailed(FailureReason)
    case noKeyFilesToRename
    case noKeyFilesToDelete
    case sshDirectoryIsNotDirectory(String)
    case sshKeygenUnavailable(ExternalToolStatus)

    var errorDescription: String? {
        message(using: .shared)
    }

    nonisolated func message(using localization: L10n) -> String {
        switch self {
        case .unavailableKeyType:
            return localization.resolve("The selected key type is unavailable. Check External Tools in Settings.")
        case .commentRequiresPublicKey:
            return localization.resolve("A public key is required to edit the comment.")
        case .emptyKeyName:
            return localization.resolve("The key name cannot be empty.")
        case .invalidPublicKey:
            return localization.resolve("The public key file is invalid or unreadable.")
        case .invalidKeyName:
            return localization.resolve("Use a file name without path separators.")
        case .keyFileMissing(let path):
            return localization.resolve("The key file does not exist: \(path)")
        case .keyNameAlreadyExists(let name):
            return localization.resolve("A key file named \(name) already exists.")
        case .keyGenerationFailed(let reason):
            let message = reason.message(using: localization)
            if message.isEmpty {
                return localization.resolve("Unable to generate the SSH key.")
            }

            return localization.resolve("Unable to generate the SSH key: \(message)")
        case .passphraseChangeRequiresPrivateKey:
            return localization.resolve("A private key is required to change the passphrase.")
        case .passphraseChangeFailed(let reason):
            let message = reason.message(using: localization)
            if message.isEmpty {
                return localization.resolve("Unable to change the key passphrase.")
            }

            return localization.resolve("Unable to change the key passphrase: \(message)")
        case .noKeyFilesToRename:
            return localization.resolve("There are no key files to rename.")
        case .noKeyFilesToDelete:
            return localization.resolve("There are no key files to delete. They may have been removed outside the app.")
        case .sshDirectoryIsNotDirectory(let path):
            return localization.resolve("The SSH directory path is not a directory: \(path)")
        case .sshKeygenUnavailable(let status):
            return status.warningMessage(using: localization) ?? localization.resolve("ssh-keygen is unavailable. Choose a valid binary in Settings.")
        }
    }
}
