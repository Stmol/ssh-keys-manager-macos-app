import Darwin
import Foundation

struct SSHConfigHostSaveRequest: Hashable, Sendable {
    var host: String
    var properties: [SSHConfigHostPropertyValue]
    /// Agent keys whose public key file must exist before the host is saved.
    var agentKeys: [SSHAgentKey] = []
    var automaticIdentitiesOnlyID: UUID?
    var confirmedAgentWarnings: SSHConfigAgentWarnings?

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

nonisolated struct SSHConfigAgentWarnings: Error, Hashable, Sendable {
    var shadowsAgent = false
    var forwardsAgent = false
}

/// Check the file's Host blocks in source order without executing Match or Include.
nonisolated struct SSHConfigAgentPolicy {
    private(set) var warnings = SSHConfigAgentWarnings()
    private(set) var usesPKCS11Provider = false

    init(host: String, properties: [SSHConfigHostPropertyValue], entries: [SSHConfigEntry], editingLine: Int? = nil) {
        func localValue(_ name: String) -> String? {
            properties.first {
                SSHConfigHostPropertyDefinition.normalizedPropertyName($0.name) == name
                    && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }?.value
        }

        let currentAgent = localValue("identityagent")
        let choseAgent = currentAgent.map { OnePasswordAgent.isSocketValue($0) } ?? false
        let currentForward = localValue("forwardagent")
        let currentProvider = localValue("pkcs11provider")
        let line = editingLine ?? .max
        let blocks = entries.filter {
            $0.lineNumber != line && $0.fields.contains { ["identityagent", "forwardagent", "pkcs11provider"].contains($0.normalizedName) }
        }
        var aliases = Set(Self.patterns(host).filter { !$0.hasPrefix("!") })
        // A new wildcard block may affect hosts with more specific settings.
        if aliases.contains(where: { $0.contains("*") || $0.contains("?") }) {
            for entry in blocks {
                for alias in Self.patterns(entry.host) where !alias.hasPrefix("!") && Self.matches(alias, patterns: host) {
                    aliases.insert(alias)
                }
            }
        }
        for alias in aliases where Self.matches(alias, patterns: host) {
            var agent: String?
            var forward: String?
            var provider: String?
            for entry in blocks {
                guard Self.matches(alias, patterns: entry.host) else { continue }
                // OpenSSH keeps the first applicable value for each of these options.
                if entry.lineNumber > line {
                    agent = agent ?? currentAgent
                    forward = forward ?? currentForward
                    provider = provider ?? currentProvider
                }
                agent = agent ?? entry.fields.first { $0.normalizedName == "identityagent" }?.value
                forward = forward ?? entry.fields.first { $0.normalizedName == "forwardagent" }?.value
                provider = provider ?? entry.fields.first { $0.normalizedName == "pkcs11provider" }?.value
            }

            if let value = provider ?? currentProvider, let argument = Self.argument(value), argument != "none" {
                usesPKCS11Provider = true
            }
            let usesAgent = (agent ?? currentAgent).map { OnePasswordAgent.isSocketValue($0) } ?? false
            if choseAgent && !usesAgent { warnings.shadowsAgent = true }
            if let value = forward ?? currentForward, let argument = Self.argument(value) {
                if ["yes", "true"].contains(argument) {
                    if usesAgent { warnings.forwardsAgent = true }
                } else if argument != "no", OnePasswordAgent.isSocketValue(value, forForwarding: true) {
                    warnings.forwardsAgent = true
                }
            }
        }
    }

    private static func argument(_ value: String) -> String? {
        SSHConfigDocument.sshConfigValue(in: value.drop(while: \.isWhitespace))?.value.lowercased()
    }

    private static func patterns(_ host: String) -> [String] {
        host.prefix { $0 != "#" }
            .split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) }
    }

    private static func matches(_ alias: String, patterns host: String) -> Bool {
        var matched = false
        for pattern in patterns(host) {
            let negated = pattern.hasPrefix("!")
            // Only * and ? are wildcards in OpenSSH; brackets are literal.
            let glob = String(pattern.dropFirst(negated ? 1 : 0))
                .replacing("\\", with: "\\\\").replacing("[", with: "\\[")
            guard fnmatch(glob, alias, 0) == 0 else { continue }
            if negated { return false }
            matched = true
        }
        return matched
    }
}
