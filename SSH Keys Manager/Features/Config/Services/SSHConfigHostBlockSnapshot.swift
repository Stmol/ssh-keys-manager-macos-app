import CryptoKit
import Foundation

struct SSHConfigHostBlockSnapshot: Equatable {
    let entry: SSHConfigEntry
    let rawText: String

    nonisolated func normalizedRawText(propertyIndent: String) -> String {
        SSHConfigLineRecord.split(rawText).enumerated().map { index, line in
            guard index > 0,
                  !line.isTrivia,
                  let directive = SSHConfigDirective(line.content),
                  directive.key != "host",
                  directive.key != "match" else {
                return line.rawText
            }

            let contentWithoutLeadingWhitespace = String(
                line.content.drop(while: { $0 == " " || $0 == "\t" })
            )
            return propertyIndent + contentWithoutLeadingWhitespace + line.lineEnding
        }.joined()
    }
}
