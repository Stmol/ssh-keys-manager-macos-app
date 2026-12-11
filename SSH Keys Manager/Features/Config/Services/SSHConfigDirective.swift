import CryptoKit
import Foundation

struct SSHConfigDirective {
    let key: String
    let name: String
    let value: String

    nonisolated init?(_ rawLine: String) {
        let trimmedLine = rawLine.trimmingCharacters(in: .whitespaces)

        guard !trimmedLine.isEmpty, !trimmedLine.hasPrefix("#") else {
            return nil
        }

        let parts = trimmedLine.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })

        guard parts.count == 2 else {
            return nil
        }

        key = parts[0].lowercased()
        name = String(parts[0])
        value = String(parts[1]).trimmingCharacters(in: .whitespaces)
    }
}
