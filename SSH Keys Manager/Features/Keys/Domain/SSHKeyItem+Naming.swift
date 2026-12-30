import Foundation

extension SSHKeyItem {
    nonisolated static var reservedNameMessage: String {
        L10n.text("This name is reserved for SSH configuration.")
    }

    // Config rotation owns these names even while backups are disabled.
    nonisolated static func isReservedFileName(_ name: String) -> Bool {
        let lowercased = name.lowercased()
        return lowercased == "config" || (1...SSHConfigBackupLimit.maximum).contains {
            lowercased == "config.backup.\($0)"
        }
    }

    nonisolated static func isValidFileName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".."
            && name.rangeOfCharacter(from: CharacterSet(charactersIn: "/:\0")) == nil
            && !name.contains(where: \.isNewline)
            && !isReservedFileName(name)
    }

    var defaultRenameName: String {
        switch kind {
        case .completePair, .privateKey:
            return name
        case .publicKey:
            return name.hasSuffix(".pub") ? String(name.dropLast(4)) : name
        }
    }

    var defaultDuplicateName: String {
        "\(defaultRenameName)-copy"
    }

    func canUseReplacementName(_ candidate: String) -> Bool {
        let trimmedName = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName != defaultRenameName && Self.isValidFileName(trimmedName)
    }
}
