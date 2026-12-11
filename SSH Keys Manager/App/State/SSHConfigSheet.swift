import Foundation
import Observation

/// Config-area sheets presented at the config area root.
enum SSHConfigSheet: Identifiable {
    case add
    case edit(SSHConfigEntry)
    case delete(SSHConfigEntry)

    var id: String {
        switch self {
        case .add:
            return "add"
        case .edit(let entry):
            return "edit:\(entry.id)"
        case .delete(let entry):
            return "delete:\(entry.id)"
        }
    }
}
