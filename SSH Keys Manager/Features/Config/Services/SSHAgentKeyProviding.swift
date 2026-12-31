import Foundation

nonisolated protocol SSHAgentKeyProviding: Sendable {
    /// List public identities and their intended paths without creating files.
    func loadKeys(inDirectory directoryPath: String, savedPaths: [String]) async -> SSHAgentSource
    /// Saves every key or none, and returns what was created.
    func savePublicKeys(_ keys: [SSHAgentKey], inDirectory directoryPath: String) async throws -> SSHSavedAgentKeys
    /// Takes back one save. Files that existed before it, or that changed
    /// since, stay in place.
    func removePublicKeys(_ savedKeys: SSHSavedAgentKeys) async
}
