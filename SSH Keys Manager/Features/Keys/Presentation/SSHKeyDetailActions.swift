import Foundation

/// The selected key's actions, grouped so the detail chain (view → content
/// → actions card) receives one value instead of eleven drilled-down
/// closures. Built once by the keys area on top of the shared model.
@MainActor
struct SSHKeyDetailActions {
    let reveal: () -> Void
    let copyPublicKey: () async -> Void
    let copyPrivateKey: () async -> Void
    let copyFingerprint: () -> Void
    let rename: (String) async throws -> Void
    let duplicate: (String) async throws -> Void
    let updateComment: (String) async throws -> Void
    let changePassphrase: (String, String) async throws -> Void
    let delete: () async throws -> Void
    let presentSheet: (SSHKeyDetailSheet) -> Void
}
