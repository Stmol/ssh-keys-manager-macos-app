import Foundation

/// Adds the settings a 1Password key needs while a host is edited.
///
/// The user's own rows win: a missing or empty row is filled, and a different
/// `IdentityAgent` is only replaced after `needsConfirmation` was answered.
/// Only rows written here are taken back, and only while they are untouched.
struct SSHConfigAgentSettings {
    private struct Edit {
        let row: SSHConfigHostPropertyValue
        /// `nil` when the row was added.
        let previousValue: String?
    }

    private var edits: [Edit] = []
    private var selections: [SSHConfigHostPropertyValue.ID: SSHConfigIdentityFileOption] = [:]
    private let savedAgentPaths: Set<String>

    /// Only this untouched edit may be omitted for an inherited smart card provider.
    func automaticIdentitiesOnlyID(in properties: [SSHConfigHostPropertyValue]) -> UUID? {
        edits.last {
            $0.row.name.lowercased() == "identitiesonly" && properties.contains($0.row)
        }?.row.id
    }

    init(properties: [SSHConfigHostPropertyValue]) {
        savedAgentPaths = properties.usesOnePasswordAgent
            ? Set(properties.compactMap(\.identityFilePath).filter { $0.hasSuffix(".pub") })
            : []
    }

    /// SSH asks one agent per host, so the 1Password agent can cut off keys
    /// that come from another one.
    func needsConfirmation(
        toChoose option: SSHConfigIdentityFileOption,
        for propertyID: SSHConfigHostPropertyValue.ID,
        in properties: [SSHConfigHostPropertyValue],
        agentOptions: [SSHConfigIdentityFileOption]
    ) -> Bool {
        guard option.agentKey != nil else {
            return false
        }
        if let agent = properties.property(named: "IdentityAgent"), !agent.isBlank {
            return !OnePasswordAgent.isSocketValue(agent.value)
        }

        let agentPaths = Set(agentOptions.map(\.value))
        return properties.contains { property in
            property.id != propertyID && property.isPublicKeyIdentity
                && !agentPaths.contains(property.identityFilePath ?? "")
        }
    }

    /// Fills the chosen `IdentityFile` row and the settings it depends on.
    mutating func choose(
        _ option: SSHConfigIdentityFileOption,
        for propertyID: SSHConfigHostPropertyValue.ID,
        in properties: inout [SSHConfigHostPropertyValue]
    ) {
        guard let index = properties.firstIndex(where: { $0.id == propertyID }) else {
            return
        }

        properties[index].replaceArgument(with: option.configValue)
        guard option.agentKey != nil else {
            selections[propertyID] = nil
            undoUnusedEdits(in: &properties)
            return
        }

        selections[propertyID] = option
        if !properties.usesOnePasswordAgent {
            write(SSHConfigDirective.identityFileArgument(OnePasswordAgent.socketPath), to: "IdentityAgent", in: &properties)
        }

        // SSH tries the configured keys first either way, so the user's own
        // value stays. "yes" also keeps every other IdentityFile of this
        // host, but it would switch off keys from a smart card provider.
        if !properties.usesPKCS11Provider, properties.property(named: "IdentitiesOnly")?.isBlank ?? true {
            write("yes", to: "IdentitiesOnly", in: &properties)
        }
    }

    /// Editing another field must never recreate a previously deleted key.
    func selectedKeys(in properties: [SSHConfigHostPropertyValue]) -> [SSHAgentKey] {
        var seenPaths = Set<String>()
        return properties.compactMap { property in
            guard let option = selection(for: property), seenPaths.insert(option.value).inserted else { return nil }
            return option.agentKey
        }
    }

    /// A manually entered .pub path may belong to a different agent.
    private func selection(for property: SSHConfigHostPropertyValue) -> SSHConfigIdentityFileOption? {
        guard let option = selections[property.id], option.value == property.identityFilePath else { return nil }
        return option
    }

    mutating func undoUnusedEdits(in properties: inout [SSHConfigHostPropertyValue]) {
        guard !edits.isEmpty else { return }
        let hasSelection = properties.contains { selection(for: $0) != nil }
        // A smart card provider may have been added after the key was chosen.
        guard !hasSelection || properties.usesPKCS11Provider else { return }

        // Newest first, because a row can be written twice.
        for editIndex in edits.indices.reversed() {
            let edit = edits[editIndex]
            if hasSelection, SSHConfigHostPropertyDefinition.normalizedPropertyName(edit.row.name) != "identitiesonly" {
                continue
            }
            edits.remove(at: editIndex)
            guard let index = properties.firstIndex(of: edit.row) else {
                continue
            }
            if let previousValue = edit.previousValue {
                properties[index].value = previousValue
            } else {
                properties.remove(at: index)
            }
        }
    }

    /// The host moved away from its 1Password keys, but `IdentityAgent` was
    /// there before this edit, so removing it is up to the user.
    func leavesUnusedAgent(in properties: [SSHConfigHostPropertyValue]) -> Bool {
        guard !savedAgentPaths.isEmpty else { return false }
        let stillUsesKey = properties.contains { property in
            guard let path = property.identityFilePath else { return false }
            return savedAgentPaths.contains(path) || selection(for: property) != nil
        }
        return !stillUsesKey && resolved(properties).usesOnePasswordAgent
    }

    /// The rows to save. Typing never moves other rows in the form, so a path
    /// typed over a chosen key is accounted for here.
    func resolved(_ properties: [SSHConfigHostPropertyValue]) -> [SSHConfigHostPropertyValue] {
        var settings = self
        var properties = properties
        settings.undoUnusedEdits(in: &properties)
        return properties
    }

    private mutating func write(_ value: String, to name: String, in properties: inout [SSHConfigHostPropertyValue]) {
        guard let existing = properties.property(named: name),
              let index = properties.firstIndex(of: existing) else {
            let row = SSHConfigHostPropertyValue(name: name, value: value)
            properties.append(row)
            edits.append(Edit(row: row, previousValue: nil))
            return
        }

        properties[index].replaceArgument(with: value)
        edits.append(Edit(row: properties[index], previousValue: existing.value))
    }
}

private extension SSHConfigHostPropertyValue {
    var argument: SSHConfigValue? {
        SSHConfigDocument.sshConfigValue(in: value.drop(while: \.isWhitespace))
    }

    mutating func replaceArgument(with replacement: String) {
        let suffix = argument?.suffix ?? ""
        value = suffix.drop(while: \.isWhitespace).first == "#" ? replacement + suffix : replacement
    }

    var isBlank: Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// SSH can only use a public key file together with an agent.
    var isPublicKeyIdentity: Bool {
        identityFilePath?.hasSuffix(".pub") ?? false
    }
}

private extension [SSHConfigHostPropertyValue] {
    var usesPKCS11Provider: Bool {
        guard let provider = property(named: "PKCS11Provider")?.argument?.value else { return false }
        return !provider.isEmpty && provider.lowercased() != "none"
    }

    var usesOnePasswordAgent: Bool {
        property(named: "IdentityAgent").map { OnePasswordAgent.isSocketValue($0.value) } ?? false
    }

    func property(named name: String) -> SSHConfigHostPropertyValue? {
        let normalizedName = SSHConfigHostPropertyDefinition.normalizedPropertyName(name)
        return first { SSHConfigHostPropertyDefinition.normalizedPropertyName($0.name) == normalizedName }
    }
}
