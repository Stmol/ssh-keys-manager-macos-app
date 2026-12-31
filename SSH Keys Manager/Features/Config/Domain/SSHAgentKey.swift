import CryptoKit
import Foundation

nonisolated enum SSHAgentProvider: String, CaseIterable, Hashable, Sendable {
    case onePassword = "1Password"

    var displayName: String { rawValue }

    var setupHint: LocalizedStringResource {
        switch self {
        case .onePassword: "In 1Password, open Settings → Developer and turn on Use the SSH Agent."
        }
    }

    var filePrefix: String {
        switch self {
        case .onePassword: "1password-"
        }
    }

    /// A naming hint for offline display only. Never authorize a write based on a path.
    static func savedProvider(for path: String) -> Self? {
        let components = path.split(separator: "/")
        guard components.dropLast().last == "agent-keys", let file = components.last else { return nil }
        return allCases.first { provider in
            file.hasPrefix(provider.filePrefix)
                && file.dropFirst(provider.filePrefix.count).wholeMatch(of: /[0-9a-f]{16}\.pub/) != nil
        }
    }
}

nonisolated enum SSHAgentStatus: Hashable, Sendable {
    case loading, unavailable, ready, failed
}

/// A successful listing (even an empty one) doesn't imply the vault is unlocked.
nonisolated struct SSHAgentSource: Hashable, Sendable {
    enum SavedFileIssue: Hashable, Sendable {
        case missing, unverifiable, mismatch
    }

    let provider: SSHAgentProvider
    let status: SSHAgentStatus
    let options: [SSHConfigIdentityFileOption]
    /// Display metadata only. A saved public key can't authorize a new selection.
    var savedOptions: [SSHConfigIdentityFileOption] = []
    var savedFileIssues: [String: SavedFileIssue] = [:]
}

/// A public key offered by an SSH agent. The private key never leaves the
/// agent, so OpenSSH needs the public key on disk to pick this identity.
nonisolated struct SSHAgentKey: Hashable, Sendable {
    let provider: SSHAgentProvider
    let name: String
    let algorithm: String
    let keyData: Data

    init(name: String, algorithm: String, keyData: Data, provider: SSHAgentProvider = .onePassword) {
        self.provider = provider
        self.name = name
        self.algorithm = algorithm
        self.keyData = keyData
    }

    /// Parses one `ssh-add -L` line: algorithm, base64 key, optional name.
    init?(publicKeyLine: String, provider: SSHAgentProvider) {
        let parts = publicKeyLine
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count >= 2, let keyData = Data(base64Encoded: String(parts[1])),
              SSHKeyStore.matchesAlgorithm(parts[0], in: keyData) else {
            return nil
        }

        let name = parts.count == 3 ? parts[2].trimmingCharacters(in: .whitespaces) : ""
        self.init(
            name: name,
            algorithm: String(parts[0]),
            keyData: keyData,
            provider: provider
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
        return "\(provider.filePrefix)\(digest).pub"
    }

    func hasSameKey(as other: SSHAgentKey) -> Bool {
        algorithm == other.algorithm && keyData == other.keyData
    }
}
