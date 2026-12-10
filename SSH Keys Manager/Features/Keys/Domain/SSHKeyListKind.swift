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
            return "All"
        case .completePairs:
            return "Complete Pairs"
        case .otherKeys:
            return "Other Files"
        }
    }
}
