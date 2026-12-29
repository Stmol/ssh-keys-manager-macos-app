import CryptoKit
import Foundation

enum SSHConfigParser {
    nonisolated static func loadEntries(from directoryPath: String) throws -> [SSHConfigEntry] {
        let configURL = sshConfigURL(for: directoryPath)

        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw SSHConfigLoadError.fileMissing(path: SSHWorkspacePath.configDisplayPath(for: directoryPath))
        }

        let contents = try String(contentsOf: configURL, encoding: .utf8)
        return parseDocument(contents, configPath: configURL.path).entries
    }

    nonisolated private static func sshConfigURL(for directoryPath: String) -> URL {
        URL(fileURLWithPath: SSHWorkspacePath.normalizeDirectoryPath(directoryPath), isDirectory: true)
            .appendingPathComponent("config")
    }

    nonisolated static func parseDocument(_ contents: String, configPath: String) -> SSHConfigDocumentSnapshot {
        // Directory loads standardize the workspace path, while direct writes
        // may pass its /private/var alias. The file itself may not exist yet.
        let url = URL(filePath: configPath, directoryHint: .notDirectory)
        let entryPath = url.deletingLastPathComponent().standardizedFileURL
            .appending(path: url.lastPathComponent, directoryHint: .notDirectory).path
        let documentFingerprint = Data(SHA256.hash(data: Data(contents.utf8)))
        let lines = SSHConfigLineRecord.split(contents)
        var segments: [SSHConfigDocumentSegment] = []
        var textBuffer = ""
        var current: PartialSSHConfigHostBlockSnapshot?

        func flushTextBuffer() {
            guard !textBuffer.isEmpty else {
                return
            }

            segments.append(.text(textBuffer))
            textBuffer = ""
        }

        func appendBlock(_ block: PartialSSHConfigHostBlockSnapshot) {
            guard let snapshot = block.snapshot(configPath: entryPath, documentFingerprint: documentFingerprint) else {
                return
            }

            segments.append(.host(snapshot))
        }

        func transitionOutOfBlock() {
            guard let current else {
                return
            }

            appendBlock(current)
            textBuffer += current.pendingTrailingTrivia
        }

        for line in lines {
            let directive = SSHConfigDirective(line.content)

            if var activeBlock = current {
                if directive?.key == "host" || directive?.key == "match" {
                    transitionOutOfBlock()
                    current = nil

                    if directive?.key == "host" {
                        flushTextBuffer()
                        current = PartialSSHConfigHostBlockSnapshot(
                            host: directive?.value ?? "",
                            lineNumber: line.number,
                            firstLine: line.rawText
                        )
                    } else {
                        textBuffer += line.rawText
                    }

                    continue
                }

                if line.isTrivia {
                    current = activeBlock.appendingPendingTrivia(line.rawText)
                    continue
                }

                activeBlock = activeBlock.confirmPendingTrivia()
                activeBlock.append(line.rawText)

                if let directive {
                    activeBlock.apply(directive)
                }

                current = activeBlock
                continue
            }

            guard let directive, directive.key == "host" else {
                textBuffer += line.rawText
                continue
            }

            flushTextBuffer()
            current = PartialSSHConfigHostBlockSnapshot(
                host: directive.value,
                lineNumber: line.number,
                firstLine: line.rawText
            )
        }

        if let current {
            appendBlock(current)
            textBuffer += current.pendingTrailingTrivia
        }

        flushTextBuffer()
        return SSHConfigDocumentSnapshot(segments: segments)
    }
}

private struct PartialSSHConfigHostBlockSnapshot {
    let host: String
    let lineNumber: Int
    private(set) var rawText: String
    private(set) var pendingTrailingTrivia: String
    var fields: [SSHConfigField]

    nonisolated init(host: String, lineNumber: Int, firstLine: String) {
        self.host = host
        self.lineNumber = lineNumber
        rawText = firstLine
        pendingTrailingTrivia = ""
        self.fields = [
            SSHConfigField(
                id: "\(lineNumber):host",
                name: "Host",
                value: host,
                normalizedName: "host"
            )
        ]
    }

    nonisolated mutating func append(_ text: String) {
        rawText += text
    }

    nonisolated func appendingPendingTrivia(_ text: String) -> Self {
        var copy = self
        copy.pendingTrailingTrivia += text
        return copy
    }

    nonisolated func confirmPendingTrivia() -> Self {
        var copy = self
        copy.rawText += copy.pendingTrailingTrivia
        copy.pendingTrailingTrivia = ""
        return copy
    }

    nonisolated mutating func apply(_ directive: SSHConfigDirective) {
        fields.append(
            SSHConfigField(
                id: "\(lineNumber):\(fields.count):\(directive.key)",
                name: directive.name,
                value: directive.value,
                normalizedName: directive.key
            )
        )
    }

    nonisolated func snapshot(configPath: String, documentFingerprint: Data) -> SSHConfigHostBlockSnapshot? {
        guard !host.isEmpty else {
            return nil
        }

        let fingerprint = SHA256.hash(data: Data(rawText.utf8))
            .map { Self.paddedHex($0) }
            .joined()
        let entry = SSHConfigEntry(
            id: "\(configPath):\(lineNumber):\(host)",
            host: host,
            lineNumber: lineNumber,
            fields: fields,
            sourceFingerprint: fingerprint,
            documentFingerprint: documentFingerprint
        )
        return SSHConfigHostBlockSnapshot(entry: entry, rawText: rawText)
    }

    /// Two-digit lowercase hex per byte, matching the previous
    /// `String(format: "%02x")` encoding of the source fingerprint.
    private nonisolated static func paddedHex(_ byte: UInt8) -> String {
        let hex = String(byte, radix: 16)
        return hex.count == 1 ? "0" + hex : hex
    }
}
