import CryptoKit
import Foundation

struct SSHConfigLineRecord: Equatable {
    let number: Int
    let content: String
    let lineEnding: String

    nonisolated var rawText: String {
        content + lineEnding
    }

    nonisolated var isBlank: Bool {
        content.trimmingCharacters(in: .whitespaces).isEmpty
    }

    nonisolated var isComment: Bool {
        let trimmed = content.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed.hasPrefix("#")
    }

    nonisolated var isTrivia: Bool {
        isBlank || isComment
    }

    nonisolated static func split(_ contents: String) -> [SSHConfigLineRecord] {
        guard !contents.isEmpty else {
            return []
        }

        let nsContents = contents as NSString
        var lines: [SSHConfigLineRecord] = []
        var lineNumber = 1
        var location = 0

        while location < nsContents.length {
            let contentStart = location

            while location < nsContents.length {
                let scalar = nsContents.character(at: location)
                if scalar == 0x0A || scalar == 0x0D {
                    break
                }

                location += 1
            }

            let content = nsContents.substring(
                with: NSRange(location: contentStart, length: location - contentStart)
            )
            var lineEnding = ""

            if location < nsContents.length {
                let scalar = nsContents.character(at: location)
                if scalar == 0x0D {
                    if location + 1 < nsContents.length,
                       nsContents.character(at: location + 1) == 0x0A {
                        lineEnding = "\r\n"
                        location += 2
                    } else {
                        lineEnding = "\r"
                        location += 1
                    }
                } else {
                    lineEnding = "\n"
                    location += 1
                }
            }

            lines.append(
                SSHConfigLineRecord(
                    number: lineNumber,
                    content: content,
                    lineEnding: lineEnding
                )
            )
            lineNumber += 1
        }

        return lines
    }
}
