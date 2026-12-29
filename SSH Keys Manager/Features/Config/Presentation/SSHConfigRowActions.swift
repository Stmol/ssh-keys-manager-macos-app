import SwiftUI

/// Actions shared by the toolbar and the config list's context menu. Built by the
/// area view on top of the shared model; the list and rows stay model-free.
struct SSHConfigRowActions {
    /// False while the app runs in read-only mode: every config mutation
    /// (add, edit, delete) writes to the existing config file and disables
    /// in every entry point.
    let canMutateExistingFiles: Bool
    let edit: (SSHConfigEntry) -> Void
    let delete: (SSHConfigEntry) -> Void
}
