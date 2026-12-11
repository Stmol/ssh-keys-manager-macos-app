import Foundation
import Observation

/// Key-area sheet presented at the keys area root.
enum SSHKeysSheet: String, Identifiable {
    case generateKey

    var id: String {
        rawValue
    }
}
