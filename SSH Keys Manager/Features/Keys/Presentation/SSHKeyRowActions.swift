import SwiftUI

/// Row-level actions presented by the keys list's context menu. Built by the
/// area view on top of the shared model; the list and rows stay model-free.
struct SSHKeyRowActions {
    /// False while the app runs in read-only mode: mutations of existing
    /// files (rename, delete) disable in every entry point.
    let canMutateExistingFiles: Bool
    let copyPublicKey: (SSHKeyItem) -> Void
    let copyPrivateKey: (SSHKeyItem) -> Void
    let copyFingerprint: (SSHKeyItem) -> Void
    let rename: (SSHKeyItem) -> Void
    let duplicate: (SSHKeyItem) -> Void
    let reveal: (SSHKeyItem) -> Void
    let delete: (SSHKeyItem) -> Void
}
