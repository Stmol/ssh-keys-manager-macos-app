import Foundation

enum SSHKeyListKind: String, CaseIterable, Identifiable {
    /// Every key the workspace contains — pairs and other files (owner
    /// decision, PR #17 remark 2: the default filter).
    case all
    case completePairs
    case otherKeys

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .all:
            return L10n.text("All")
        case .completePairs:
            return L10n.text("Complete Pairs")
        case .otherKeys:
            return L10n.text("Other Files")
        }
    }
}
