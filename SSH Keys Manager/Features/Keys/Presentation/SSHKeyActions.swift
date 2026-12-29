import Foundation

/// Shared by the sidebar, toolbar and detail. Each action uses the rendered
/// key, even if the selection changes before an asynchronous copy starts.
@MainActor
struct SSHKeyActions {
    let canMutateExistingFiles: Bool
    let copyPublicKey: (SSHKeyItem) -> Void
    let copyPrivateKey: (SSHKeyItem) -> Void
    let copyFingerprint: (SSHKeyItem) -> Void
    let copyPath: (String) -> Void
    let reveal: (SSHKeyItem) -> Void
    let presentSheet: (SSHKeyDetailSheet) -> Void
    let editPassphrase: (SSHKeyItem) -> Void

    init(model: AppModel) {
        canMutateExistingFiles = !model.isReadOnlyModeEnabled
        copyPublicKey = { key in
            Task { await model.copyPublicKey(for: key) }
        }
        copyPrivateKey = { key in
            Task { await model.copyPrivateKey(for: key) }
        }
        copyFingerprint = model.copyFingerprint(for:)
        copyPath = model.keyActions.copyToPasteboard
        reveal = model.revealKeyInFinder
        presentSheet = model.presentKeyDetailSheet
        editPassphrase = { key in
            model.presentKeyDetailSheet(model.keyDetailSheetForPassphrase(for: key))
        }
    }
}
