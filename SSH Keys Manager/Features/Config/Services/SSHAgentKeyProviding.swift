import Foundation

nonisolated protocol SSHAgentKeyProviding: Sendable {
    /// Keys the agent offers now. Empty when the agent is not available.
    func loadKeys() async -> [SSHAgentKey]
    func savePublicKeys(_ keys: [SSHAgentKey], inDirectory directoryPath: String) async throws
}
