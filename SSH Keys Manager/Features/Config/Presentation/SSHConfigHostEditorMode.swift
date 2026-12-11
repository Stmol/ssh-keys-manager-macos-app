import SwiftUI

enum SSHConfigHostEditorMode {
    case add
    case edit

    var title: String {
        switch self {
        case .add:
            return "Add Host Entry"
        case .edit:
            return "Edit Host Entry"
        }
    }

    var saveTitle: String {
        switch self {
        case .add:
            return "Add Host"
        case .edit:
            return "Save Changes"
        }
    }

    var helperText: String {
        switch self {
        case .add:
            return "The new Host block will be appended to the end of the config file with a blank line before it."
        case .edit:
            return "Changes will replace the selected Host block in the config file."
        }
    }
}
