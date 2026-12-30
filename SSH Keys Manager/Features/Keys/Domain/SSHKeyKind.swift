import Foundation

nonisolated enum SSHKeyKind: String, Hashable, Sendable {
    case completePair
    case privateKey
    case publicKey

    var title: String {
        switch self {
        case .completePair:
            return L10n.text("Complete Pair")
        case .privateKey:
            return L10n.text("Private Key")
        case .publicKey:
            return L10n.text("Public Key")
        }
    }
}
