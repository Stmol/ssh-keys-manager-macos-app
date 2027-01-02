import Foundation

struct SSHKeyGenerationRequest {
    let fileName: String
    let keyType: SSHKeyGenerationType
    let comment: String
    let passphrase: String?
}

nonisolated enum SSHKeyGenerationType: String, CaseIterable, Identifiable, Sendable {
    case ed25519
    case rsa
    case ecdsa
    case mldsa44 = "mldsa44-ed25519"
    case mldsa87 = "mldsa87-p384"

    var isHybrid: Bool { self == .mldsa44 || self == .mldsa87 }

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .ed25519:
            return "ED25519"
        case .rsa:
            return "RSA 4096"
        case .ecdsa:
            return "ECDSA P-256"
        case .mldsa44:
            return "ML-DSA-44 + Ed25519"
        case .mldsa87:
            return "ML-DSA-87 + ECDSA P-384"
        }
    }

    var defaultFileName: String {
        switch self {
        case .ed25519:
            return "id_ed25519"
        case .rsa:
            return "id_rsa"
        case .ecdsa:
            return "id_ecdsa"
        case .mldsa44:
            return "id_mldsa44_ed25519"
        case .mldsa87:
            return "id_mldsa87_p384"
        }
    }

    var sshKeygenType: String { rawValue }

    var publicKeyAlgorithm: String {
        switch self {
        case .ed25519:
            return "ssh-ed25519"
        case .rsa:
            return "ssh-rsa"
        case .ecdsa:
            return "ecdsa-sha2-nistp256"
        case .mldsa44:
            return "ssh-mldsa44-ed25519"
        case .mldsa87:
            return "ssh-mldsa87-p384"
        }
    }

    var bitCount: Int? {
        switch self {
        case .ed25519, .mldsa44, .mldsa87:
            return nil
        case .rsa:
            return 4096
        case .ecdsa:
            return 256
        }
    }
}
