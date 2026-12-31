import Foundation

enum SSHConfigMutation: Hashable, Sendable {
    case add(SSHConfigHostSaveRequest)
    case update(entry: SSHConfigEntry, request: SSHConfigHostSaveRequest)
    case delete(entry: SSHConfigEntry)

    /// Editing an existing host can enable forwarding without selecting a new key.
    nonisolated var needsAgentCheck: Bool {
        let names = ["identityagent", "forwardagent"]
        switch self {
        case .delete:
            return false
        case .add(let request):
            return !request.agentKeys.isEmpty || request.writableProperties.contains {
                names.contains(SSHConfigHostPropertyDefinition.normalizedPropertyName($0.name))
            }
        case .update(let entry, let request):
            if !request.agentKeys.isEmpty || entry.host != request.trimmedHost { return true }
            let properties = request.writableProperties
            return names.contains { name in
                let old = entry.fields.first { $0.normalizedName == name }?.value
                let new = properties.first { SSHConfigHostPropertyDefinition.normalizedPropertyName($0.name) == name }?.value
                return old != new
            }
        }
    }

    nonisolated func resolvingAgentSettings(in entries: @autoclosure () -> [SSHConfigEntry]) throws -> Self {
        guard needsAgentCheck else { return self }
        var request: SSHConfigHostSaveRequest
        let edited: SSHConfigEntry?
        switch self {
        case .add(let newHost):
            request = newHost
            edited = nil
        case .update(let entry, let updatedHost):
            request = updatedHost
            edited = entry
        case .delete:
            return self
        }
        let policy = SSHConfigAgentPolicy(
            host: request.trimmedHost, properties: request.writableProperties,
            entries: entries(), editingLine: edited?.lineNumber
        )
        let warnings = policy.warnings
        if (warnings.shadowsAgent || warnings.forwardsAgent), warnings != request.confirmedAgentWarnings {
            throw warnings
        }
        guard policy.usesPKCS11Provider, let id = request.automaticIdentitiesOnlyID else { return self }
        request.properties.removeAll { $0.id == id }
        return edited.map { .update(entry: $0, request: request) } ?? .add(request)
    }
}

nonisolated protocol SSHConfigStorageManaging: Sendable {
    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry]
    func loadAgentContext(from directoryPath: String) async throws -> [SSHConfigEntry]
    func checkAgentSettings(_ mutation: SSHConfigMutation, inDirectory directoryPath: String) async throws
    func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws
    func renameIdentityFileReferences(
        _ replacements: [String: String],
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws
    func createEmptyConfig(inDirectory directoryPath: String) async throws
}

extension SSHConfigStorageManaging {
    nonisolated func loadAgentContext(from directoryPath: String) async throws -> [SSHConfigEntry] {
        try await loadEntries(from: directoryPath)
    }

    nonisolated func checkAgentSettings(_ mutation: SSHConfigMutation, inDirectory directoryPath: String) async throws {
        let entries = try await loadAgentContext(from: directoryPath)
        _ = try mutation.resolvingAgentSettings(in: entries)
    }

    /// Advisory only. Saving rechecks the policy against the latest document.
    @concurrent
    nonisolated func previewIdentitiesOnly(
        _ request: SSHConfigHostSaveRequest, inDirectory directoryPath: String, editingLine: Int?
    ) async -> UUID? {
        guard let id = request.automaticIdentitiesOnlyID,
              let entries = try? await loadAgentContext(from: directoryPath) else { return nil }
        let policy = SSHConfigAgentPolicy(
            host: request.trimmedHost, properties: request.writableProperties, entries: entries, editingLine: editingLine
        )
        return policy.usesPKCS11Provider ? nil : id
    }

    nonisolated func renameIdentityFileReferences(
        _ replacements: [String: String],
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {}
}

actor SSHConfigStorage: SSHConfigStorageManaging {
    func loadAgentContext(from directoryPath: String) async throws -> [SSHConfigEntry] {
        try SSHConfigDocument.loadIfPresent(fromDirectory: directoryPath)?.agentContext ?? []
    }

    func loadEntries(from directoryPath: String) async throws -> [SSHConfigEntry] {
        try SSHConfigDocument.load(fromDirectory: directoryPath).entries
    }

    func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        var document = try SSHConfigDocument.loadOrCreateForMutation(
            mutation,
            fromDirectory: directoryPath
        )
        // A different process may have changed the config since the preflight.
        try document.applyHostMutation(
            mutation.resolvingAgentSettings(in: document.agentContext),
            propertyIndentation: propertyIndentation
        )
        try document.write(
            propertyIndentation: propertyIndentation,
            backupLimit: backupLimit
        )
    }

    func renameIdentityFileReferences(
        _ replacements: [String: String],
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) async throws {
        guard !replacements.isEmpty else {
            return
        }

        guard var document = try SSHConfigDocument.loadIfPresent(fromDirectory: directoryPath),
              document.renameIdentityFileReferences(replacements) else {
            return
        }

        try document.write(
            propertyIndentation: propertyIndentation,
            backupLimit: backupLimit
        )
    }

    func createEmptyConfig(inDirectory directoryPath: String) async throws {
        try SSHConfigDocument.createEmptyIfMissing(inDirectory: directoryPath)
    }
}
