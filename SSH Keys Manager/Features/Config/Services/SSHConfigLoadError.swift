import CryptoKit
import Foundation

enum SSHConfigLoadError: LocalizedError {
    case fileMissing(path: String)

    var errorDescription: String? {
        switch self {
        case .fileMissing(let path):
            return "SSH config file does not exist at \(path)."
        }
    }
}
