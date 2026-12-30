import Foundation

/// Pure key-file inventory value: shared across the MainActor UI layer and
/// the nonisolated storage services, so it is nonisolated and Sendable.
nonisolated struct SSHKeyItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let publicKeyPath: String?
    /// Only the public record from the scan that produced this fingerprint.
    let publicKeyLine: String?
    let privateKeyPath: String?
    let filePath: String
    let kind: SSHKeyKind
    let type: String
    let fingerprint: String?
    let comment: String
    let createdAt: Date
    let isPassphraseProtected: Bool
    /// Path of the containing folder relative to the SSH keys directory,
    /// or `nil` when the key lives directly in the SSH keys directory.
    let relativeDirectory: String?

    init(
        id: String,
        name: String,
        publicKeyPath: String?,
        publicKeyLine: String? = nil,
        privateKeyPath: String?,
        filePath: String,
        kind: SSHKeyKind,
        type: String,
        fingerprint: String?,
        comment: String,
        createdAt: Date,
        isPassphraseProtected: Bool,
        relativeDirectory: String? = nil
    ) {
        self.id = id
        self.name = name
        self.publicKeyPath = publicKeyPath
        self.publicKeyLine = publicKeyLine
        self.privateKeyPath = privateKeyPath
        self.filePath = filePath
        self.kind = kind
        self.type = type
        self.fingerprint = fingerprint
        self.comment = comment
        self.createdAt = createdAt
        self.isPassphraseProtected = isPassphraseProtected
        self.relativeDirectory = relativeDirectory
    }

    var displayType: String {
        switch type {
        case "OPENSSH PRIVATE KEY": L10n.text("OpenSSH Private Key")
        case "RSA PRIVATE KEY": L10n.text("RSA Private Key")
        case "EC PRIVATE KEY": L10n.text("EC Private Key")
        case "DSA PRIVATE KEY": L10n.text("DSA Private Key")
        case "PRIVATE KEY": L10n.text("Private Key")
        case "sk-ssh-ed25519": L10n.text("Security Key ED25519")
        case "sk-ecdsa": L10n.text("Security Key ECDSA")
        default: type
        }
    }

    var displayComment: String {
        guard comment.isEmpty else { return comment }
        return publicKeyPath == nil ? L10n.text("No public key") : L10n.text("No comment")
    }

    var passphraseStatus: String? {
        guard privateKeyPath != nil else { return nil }
        return isPassphraseProtected ? L10n.text("yes") : L10n.text("no")
    }

    /// File name qualified with its subfolder, e.g. `personal/id_ed25519`, so
    /// keys that share a file name in different folders remain distinguishable.
    /// Falls back to the plain file name for keys in the SSH keys directory root.
    var displayName: String {
        guard let relativeDirectory, !relativeDirectory.isEmpty else {
            return name
        }

        return "\(relativeDirectory)/\(name)"
    }

    static func fuzzyMatch(query: String, in text: String) -> Bool {
        guard !query.isEmpty else { return true }
        let queryChars = query.lowercased()
        let textChars = text.lowercased()
        var qi = queryChars.startIndex
        var ti = textChars.startIndex
        while qi < queryChars.endIndex, ti < textChars.endIndex {
            if queryChars[qi] == textChars[ti] {
                qi = textChars.index(after: qi)
            }
            ti = textChars.index(after: ti)
        }
        return qi == queryChars.endIndex
    }
}
