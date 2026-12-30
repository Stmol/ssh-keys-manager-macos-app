import Foundation

nonisolated protocol SSHAgentKeyProviding: Sendable {
    /// Keys the agent offers now. Empty when the agent is not available.
    func loadKeys() async -> [SSHAgentKey]
    /// Saves every key or none, and returns what was created.
    func savePublicKeys(_ keys: [SSHAgentKey], inDirectory directoryPath: String) async throws -> SSHSavedAgentKeys
    /// Takes back one save. Files that existed before it, or that changed
    /// since, stay in place.
    func removePublicKeys(_ savedKeys: SSHSavedAgentKeys) async
}
