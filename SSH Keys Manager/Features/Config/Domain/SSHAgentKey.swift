import CryptoKit
import Foundation

/// A public key offered by an SSH agent. The private key never leaves the
/// agent, so OpenSSH needs the public key on disk to pick this identity.
nonisolated struct SSHAgentKey: Hashable, Sendable {
    let name: String
    let algorithm: String
    let keyData: Data

    init(name: String, algorithm: String, keyData: Data) {
        self.name = name
        self.algorithm = algorithm
        self.keyData = keyData
    }

    /// Parses one `ssh-add -L` line: algorithm, base64 key, optional name.
    init?(publicKeyLine: String) {
        let parts = publicKeyLine
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count >= 2, let keyData = Data(base64Encoded: String(parts[1])) else {
            return nil
        }

        let name = parts.count == 3 ? parts[2].trimmingCharacters(in: .whitespaces) : ""
        self.init(
            name: name.isEmpty ? String(parts[0]) : name,
            algorithm: String(parts[0]),
            keyData: keyData
        )
    }

    /// The file leaves out the name. Agent item names can describe servers or
    /// clients, and SSH folders are often synced or shared.
    var publicKeyLine: String {
        "\(algorithm) \(keyData.base64EncodedString())"
    }

    var fingerprint: String {
        SSHKeyStore.fingerprint(forPublicKeyData: keyData)
    }

    /// Built from the key alone, so different keys never share a file.
    var fileName: String {
        let digest = SHA256.hash(data: keyData)
            .prefix(8)
            .map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }
            .joined()
        return "1password-\(digest).pub"
    }

    func hasSameKey(as other: SSHAgentKey) -> Bool {
        algorithm == other.algorithm && keyData == other.keyData
    }
}
