import Foundation

nonisolated enum SSHKeyKind: String, Hashable, Sendable {
    case completePair
    case privateKey
    case publicKey

    var title: String {
        switch self {
        case .completePair:
            return "Complete Pair"
        case .privateKey:
            return "Private Key"
        case .publicKey:
            return "Public Key"
        }
    }
}
