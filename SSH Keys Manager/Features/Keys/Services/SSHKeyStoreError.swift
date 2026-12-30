import CryptoKit
import Darwin
import Foundation

enum SSHKeyStoreError: LocalizedError {
    case commentRequiresPublicKey
    case emptyKeyName
    case invalidPublicKey
    case invalidKeyName
    case keyFileMissing(String)
    case keyNameAlreadyExists(String)
    case keyGenerationFailed(String)
    case passphraseChangeRequiresPrivateKey
    case passphraseChangeFailed(String)
    case noKeyFilesToRename
    case noKeyFilesToDelete
    case sshDirectoryIsNotDirectory(String)
    case sshKeygenUnavailable(ExternalToolStatus)

    var errorDescription: String? {
        switch self {
        case .commentRequiresPublicKey:
            return L10n.text("A public key is required to edit the comment.")
        case .emptyKeyName:
            return L10n.text("The key name cannot be empty.")
        case .invalidPublicKey:
            return L10n.text("The public key file is invalid or unreadable.")
        case .invalidKeyName:
            return L10n.text("Use a file name without path separators.")
        case .keyFileMissing(let path):
            return L10n.text("The key file does not exist: \(path)")
        case .keyNameAlreadyExists(let name):
            return L10n.text("A key file named \(name) already exists.")
        case .keyGenerationFailed(let message):
            if message.isEmpty {
                return L10n.text("Unable to generate the SSH key.")
            }

            return L10n.text("Unable to generate the SSH key: \(message)")
        case .passphraseChangeRequiresPrivateKey:
            return L10n.text("A private key is required to change the passphrase.")
        case .passphraseChangeFailed(let message):
            if message.isEmpty {
                return L10n.text("Unable to change the key passphrase.")
            }

            return L10n.text("Unable to change the key passphrase: \(message)")
        case .noKeyFilesToRename:
            return L10n.text("There are no key files to rename.")
        case .noKeyFilesToDelete:
            return L10n.text("There are no key files to delete. They may have been removed outside the app.")
        case .sshDirectoryIsNotDirectory(let path):
            return L10n.text("The SSH directory path is not a directory: \(path)")
        case .sshKeygenUnavailable(let status):
            return status.warningMessage ?? L10n.text("ssh-keygen is unavailable. Choose a valid binary in Settings.")
        }
    }
}
