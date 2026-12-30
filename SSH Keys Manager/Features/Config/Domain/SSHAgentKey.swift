import CryptoKit
import Foundation

/// A public key offered by an SSH agent. The private key never leaves the
/// agent, so OpenSSH needs the public key on disk to pick this identity.
nonisolated struct SSHAgentKey: Hashable, Sendable {
    let name: String
    let algorithm: String
    let encodedKey: String

    init(name: String, algorithm: String, encodedKey: String) {
        self.name = name
        self.algorithm = algorithm
        self.encodedKey = encodedKey
    }

    /// Parses one `ssh-add -L` line: algorithm, base64 key, optional name.
    init?(publicKeyLine: String) {
        let parts = publicKeyLine
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count >= 2, Data(base64Encoded: String(parts[1])) != nil else {
            return nil
        }

        let name = parts.count == 3 ? parts[2].trimmingCharacters(in: .whitespaces) : ""
        self.init(
            name: name.isEmpty ? String(parts[0]) : name,
            algorithm: String(parts[0]),
            encodedKey: String(parts[1])
        )
    }

    var publicKeyLine: String {
        "\(algorithm) \(encodedKey) \(name)"
    }

    /// The key digest keeps names unique, so keys that share a name (or a key
    /// replaced under the same name) never overwrite each other's file.
    var fileName: String {
        let words = name.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        let readableName = words.isEmpty ? "key" : String(words.joined(separator: "-").prefix(40))
        let digest = SHA256.hash(data: Data(encodedKey.utf8))
            .prefix(4)
            .map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }
            .joined()
        return "\(readableName)-\(digest).pub"
    }

    func hasSameKey(as other: SSHAgentKey) -> Bool {
        algorithm == other.algorithm && encodedKey == other.encodedKey
    }
}
