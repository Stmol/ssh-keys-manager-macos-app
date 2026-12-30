import Foundation

struct SSHConfigHostSaveRequest: Hashable, Sendable {
    var host: String
    var properties: [SSHConfigHostPropertyValue]
    /// Agent keys whose public key file must exist before the host is saved.
    var agentKeys: [SSHAgentKey] = []

    nonisolated var trimmedHost: String {
        host.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated var writableProperties: [SSHConfigHostPropertyValue] {
        properties.filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}
