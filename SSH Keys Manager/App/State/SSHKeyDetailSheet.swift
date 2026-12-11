import Foundation
import Observation

/// Key-detail sheets presented at the keys area root.
/// Key-detail sheet presented at the shell level. The case CAPTURES its
/// target key (the config-side pattern, PR #17 review round 8 F1): macOS
/// sheets do not block the menu bar, and the Keys-menu filter toggles can
/// move or empty the live selection while a sheet is open — a sheet whose
/// action re-resolved `selectedKey` would silently retarget onto whatever
/// the filter moved the selection to (open Delete for A, switch filter,
/// confirm — the wrong key dies) or no-op entirely. Every sheet action
/// calls the model's captured-key operation (`deleteKey`, `renameKey`, …),
/// so the presented key is the acted-on key regardless of mid-sheet
/// selection changes.
enum SSHKeyDetailSheet: Identifiable {
    case editComment(SSHKeyItem)
    case changePassphrase(SSHKeyItem)
    case addPassphrase(SSHKeyItem)
    case rename(SSHKeyItem)
    case duplicate(SSHKeyItem)
    case delete(SSHKeyItem)

    var id: String {
        "\(name)-\(key.id)"
    }

    var key: SSHKeyItem {
        switch self {
        case .editComment(let key), .changePassphrase(let key), .addPassphrase(let key),
             .rename(let key), .duplicate(let key), .delete(let key):
            return key
        }
    }

    private var name: String {
        switch self {
        case .editComment: return "editComment"
        case .changePassphrase: return "changePassphrase"
        case .addPassphrase: return "addPassphrase"
        case .rename: return "rename"
        case .duplicate: return "duplicate"
        case .delete: return "delete"
        }
    }
}
