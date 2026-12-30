import SwiftUI

enum SSHConfigHostEditorMode {
    case add
    case edit

    var title: String {
        switch self {
        case .add:
            return L10n.text("Add Host Entry")
        case .edit:
            return L10n.text("Edit Host Entry")
        }
    }

    var saveTitle: String {
        switch self {
        case .add:
            return L10n.text("Add Host")
        case .edit:
            return L10n.text("Save Changes")
        }
    }

    var helperText: String {
        switch self {
        case .add:
            return L10n.text("The new Host block will be appended to the end of the config file with a blank line before it.")
        case .edit:
            return L10n.text("Changes will replace the selected Host block in the config file.")
        }
    }
}
