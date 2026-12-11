import SwiftUI

/// Key-detail sheet content. The sheet's case carries its target key
/// (PR #17 review round 8 F1), so the sheet renders the CAPTURED key —
/// not the live selection — and every action calls the model's
/// captured-key operation (`deleteKey`, `renameKey`, …): a filter
/// toggle from the menu bar mid-sheet can move or empty the live
/// selection, but the acted-on key stays the presented one.
struct KeyDetailSheetContent: View {
    let sheet: SSHKeyDetailSheet
    let model: AppModel

    var body: some View {
        let key = sheet.key

        switch sheet {
        case .editComment:
            EditSSHKeyCommentView(
                keyName: key.name,
                initialComment: key.comment == "No comment" ? "" : key.comment,
                onSave: { comment in
                    try await model.updateKeyComment(key, comment: comment)
                }
            )
        case .changePassphrase:
            ChangeSSHKeyPassphraseView(
                keyName: key.name,
                onSave: { oldPassphrase, newPassphrase in
                    try await model.changeKeyPassphrase(
                        key,
                        oldPassphrase: oldPassphrase,
                        newPassphrase: newPassphrase
                    )
                }
            )
        case .addPassphrase:
            AddSSHKeyPassphraseView(
                keyName: key.name,
                onSave: { newPassphrase in
                    try await model.changeKeyPassphrase(
                        key,
                        oldPassphrase: "",
                        newPassphrase: newPassphrase
                    )
                }
            )
        case .rename:
            SSHKeyNameEditorView(
                mode: .rename,
                key: key,
                onSave: { newName in
                    try await model.renameKey(key, to: newName)
                }
            )
        case .duplicate:
            SSHKeyNameEditorView(
                mode: .duplicate,
                key: key,
                onSave: { newName in
                    try await model.duplicateKey(key, to: newName)
                }
            )
        case .delete:
            DeleteSSHKeyConfirmationView(
                key: key,
                onDelete: {
                    try await model.deleteKey(key)
                }
            )
        }
    }
}
