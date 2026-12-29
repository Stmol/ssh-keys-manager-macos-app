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

        let keyword = trimmedLine.prefix { !$0.isWhitespace && $0 != "=" }
        guard !keyword.isEmpty, let argument = Self.argument(afterKeyword: trimmedLine.dropFirst(keyword.count)) else {
            return nil
        }

        key = keyword.lowercased()
        name = String(keyword)
        value = String(argument)
    }

    nonisolated static func argument(afterKeyword remainder: Substring) -> Substring? {
        guard let separator = remainder.first, separator.isWhitespace || separator == "=" else {
            return nil
        }
        var argument = remainder.drop(while: \.isWhitespace)
        if argument.first == "=" {
            argument = argument.dropFirst().drop(while: \.isWhitespace)
        }
        return argument.isEmpty ? nil : argument
    }
}
