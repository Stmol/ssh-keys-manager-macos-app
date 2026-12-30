import Darwin
import Foundation

enum SSHConfigWriterError: LocalizedError, Equatable, Sendable {
    case emptyHost
    case invalidHost
    case invalidPropertyName(String)
    case invalidPropertyValue(String)
    case duplicateProperty(String)
    case hostBlockNotFound

    var errorDescription: String? {
        switch self {
        case .emptyHost:
            return L10n.text("Host alias is required.")
        case .invalidHost:
            return L10n.text("Host alias cannot contain line breaks.")
        case .invalidPropertyName(let name):
            return L10n.text("\(name) is not a valid SSH config property name.")
        case .invalidPropertyValue(let name):
            return L10n.text("\(name) value cannot contain line breaks.")
        case .duplicateProperty(let name):
            return L10n.text("Keep only one \(name) value. Remove or clear the extra rows.")
        case .hostBlockNotFound:
            return L10n.text("SSH config changed. Reload it and select the entry again.")
        }
    }
}

enum SSHConfigWriter {
    nonisolated static var propertyIndent: String { "    " }
    nonisolated private static var newline: String { "\n" }

    nonisolated static func apply(
        _ mutation: SSHConfigMutation,
        inDirectory directoryPath: String,
        propertyIndentation: SSHConfigHostPropertyIndentation = .default,
        backupLimit: Int = SSHConfigBackupLimit.default
    ) throws {
        let directoryURL: URL

        switch mutation {
        case .add:
            directoryURL = try preparedConfigDirectoryURL(for: directoryPath)
        case .update, .delete:
            directoryURL = URL(
                filePath: (directoryPath as NSString).expandingTildeInPath,
                directoryHint: .isDirectory
            )
        }

        try apply(
            mutation,
            in: directoryURL.appending(path: "config"),
            propertyIndentation: propertyIndentation,
            backupLimit: backupLimit
        )
    }

    nonisolated static func apply(
        _ mutation: SSHConfigMutation,
        in configURL: URL,
        propertyIndentation: SSHConfigHostPropertyIndentation = .default,
        backupLimit: Int = SSHConfigBackupLimit.default
    ) throws {
        if case .add(let request) = mutation, !FileManager.default.fileExists(atPath: configURL.path) {
            let entry = try renderedEntry(for: request, propertyIndentation: propertyIndentation)
            try Data(entry.utf8).write(to: configURL, options: .withoutOverwriting)
            return
        }

        var document = try SSHConfigDocument.load(from: configURL)
        try document.applyHostMutation(mutation, propertyIndentation: propertyIndentation)
        try document.write(propertyIndentation: propertyIndentation, backupLimit: backupLimit)
    }

    nonisolated static func appendHost(_ request: SSHConfigHostSaveRequest, toDirectory directoryPath: String) throws {
        try apply(.add(request), inDirectory: directoryPath)
    }

    nonisolated static func createEmptyConfig(inDirectory directoryPath: String) throws {
        let directoryURL = URL(
            filePath: SSHWorkspacePath.normalizeDirectoryPath(directoryPath),
            directoryHint: .isDirectory
        )
        let configURL = directoryURL.appending(path: "config")

        // The create action is available in read-only mode. Never replace a
        // symlink or an entry that appeared after the workspace was scanned.
        let descriptor = Darwin.open(configURL.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        if descriptor >= 0 {
            Darwin.close(descriptor)
            return
        }
        let code = errno
        guard code == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO) }
        // Add Host also calls this method when the config already exists.
        _ = try SSHConfigDocument.existingFile(at: configURL)
    }

    nonisolated static func appendHost(_ request: SSHConfigHostSaveRequest, to configURL: URL) throws {
        try apply(.add(request), in: configURL)
    }

    nonisolated static func replaceHost(
        _ entry: SSHConfigEntry,
        with request: SSHConfigHostSaveRequest,
        inDirectory directoryPath: String
    ) throws {
        try apply(.update(entry: entry, request: request), inDirectory: directoryPath)
    }

    nonisolated static func replaceHost(
        _ entry: SSHConfigEntry,
        with request: SSHConfigHostSaveRequest,
        in configURL: URL
    ) throws {
        try apply(.update(entry: entry, request: request), in: configURL)
    }

    nonisolated static func deleteHost(_ entry: SSHConfigEntry, inDirectory directoryPath: String) throws {
        try apply(.delete(entry: entry), inDirectory: directoryPath)
    }

    nonisolated static func deleteHost(_ entry: SSHConfigEntry, in configURL: URL) throws {
        try apply(.delete(entry: entry), in: configURL)
    }

    nonisolated static func validationError(for request: SSHConfigHostSaveRequest) -> SSHConfigWriterError? {
        let host = request.trimmedHost

        guard !host.isEmpty else {
            return .emptyHost
        }

        guard !host.contains(where: \.isNewline) else {
            return .invalidHost
        }

        var seenNames = Set<String>()
        for property in request.writableProperties {
            let name = property.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = property.value.trimmingCharacters(in: .whitespacesAndNewlines)

            guard isValidPropertyName(name) else {
                return .invalidPropertyName(name)
            }

            guard !value.contains(where: \.isNewline) else {
                return .invalidPropertyValue(name)
            }

            if !seenNames.insert(name.lowercased()).inserted,
               !SSHConfigHostPropertyDefinition.allowsMultipleValues(name) {
                return .duplicateProperty(name)
            }
        }
        return nil
    }

    nonisolated static func renderedEntry(
        for request: SSHConfigHostSaveRequest,
        lineEnding: String = newline,
        propertyIndentation: SSHConfigHostPropertyIndentation = .default
    ) throws -> String {
        if let error = validationError(for: request) {
            throw error
        }

        var lines = [renderedDirective("Host", value: request.trimmedHost)]
        for property in request.writableProperties {
            let name = property.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = property.value.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append(propertyIndentation.value + renderedDirective(name, value: value))
        }

        return lines.joined(separator: lineEnding) + lineEnding
    }

    nonisolated private static func renderedDirective(_ name: String, value: String) -> String {
        // OpenSSH consumes the first unquoted '=' after the keyword as a separator.
        let separator = value.first == "=" ? " = " : " "
        return name + separator + value
    }

    nonisolated static func append(entry: String, to existingContents: String) -> String {
        let lineEnding = preferredLineEnding(for: existingContents)
        let normalizedEntry = normalizeLineEndings(in: entry, to: lineEnding)
        let snapshot = SSHConfigParser.parseDocument(existingContents, configPath: "/tmp/config")
        guard let updatedSnapshot = try? snapshot.appendingHost(
            with: normalizedEntry,
            configPath: "/tmp/config",
            lineEnding: lineEnding
        ) else {
            return existingContents + appendSeparator(for: existingContents, lineEnding: lineEnding) + normalizedEntry
        }

        return updatedSnapshot.renderedContents(normalizingHostIndentation: true)
    }

    nonisolated static func replace(
        entry: SSHConfigEntry,
        with renderedEntry: String,
        in existingContents: String,
        configPath: String
    ) throws -> String {
        let lineEnding = preferredLineEnding(for: existingContents)
        let normalizedEntry = normalizeLineEndings(in: renderedEntry, to: lineEnding)
        let snapshot = SSHConfigParser.parseDocument(existingContents, configPath: configPath)
        return try snapshot.replacingHost(matching: entry, with: normalizedEntry, configPath: configPath)
            .renderedContents(normalizingHostIndentation: true)
    }

    nonisolated static func deleteHost(
        entry: SSHConfigEntry,
        from existingContents: String,
        configPath: String
    ) throws -> String {
        let snapshot = SSHConfigParser.parseDocument(existingContents, configPath: configPath)
        return try snapshot.removingHost(matching: entry).renderedContents(normalizingHostIndentation: true)
    }

    nonisolated private static func isValidPropertyName(_ name: String) -> Bool {
        let normalizedName = name.lowercased()
        guard normalizedName != "host", normalizedName != "match" else {
            return false
        }

        return !name.isEmpty && name.allSatisfy { character in
            character.isLetter || character.isNumber
        }
    }

    nonisolated private static func preparedConfigDirectoryURL(for path: String) throws -> URL {
        let directoryURL = URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
        var isDirectory: ObjCBool = false
        let fileManager = FileManager.default

        if fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else {
                throw CocoaError(.fileWriteFileExists)
            }

            return directoryURL
        }

        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        return directoryURL
    }

    nonisolated static func createBackupIfNeeded(for configURL: URL, limit: Int) throws {
        let clampedLimit = SSHConfigBackupLimit.clamped(limit)
        guard clampedLimit > 0 else {
            return
        }

        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: configURL.path) else {
            return
        }

        let source = try SSHConfigDocument.existingFile(at: configURL)
        // Check the whole chain before discarding even the oldest backup.
        let existing = try (1...SSHConfigBackupLimit.maximum).filter { index in
            let url = backupURL(for: configURL, index: index)
            // Inspect the entry itself. fileExists follows links and hides
            // dangling ones, so rotation could discard a backup before failing.
            let attributes: [FileAttributeKey: Any]
            do {
                attributes = try fileManager.attributesOfItem(atPath: url.path)
            } catch CocoaError.fileReadNoSuchFile {
                return false
            }
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  url.resolvingSymlinksInPath() != source else {
                throw CocoaError(.fileWriteFileExists)
            }
            // Older versions allowed private keys to occupy a backup slot.
            let contents = try String(contentsOf: url, encoding: .utf8)
            guard !contents.contains("PRIVATE KEY-----") else {
                throw CocoaError(.fileWriteFileExists)
            }
            return true
        }

        for index in existing.reversed() {
            let sourceURL = backupURL(for: configURL, index: index)
            if index >= clampedLimit {
                guard Darwin.unlink(sourceURL.path) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            } else {
                let destinationURL = backupURL(for: configURL, index: index + 1)
                try fileManager.moveItem(at: sourceURL, to: destinationURL)
            }
        }

        try fileManager.copyItem(at: source, to: backupURL(for: configURL, index: 1))
    }

    nonisolated private static func backupURL(for configURL: URL, index: Int) -> URL {
        configURL.deletingLastPathComponent()
            .appending(path: "\(configURL.lastPathComponent).backup.\(index)")
    }

    /// The blank-line separation to place before an appended Host block:
    /// none when the file already ends with a blank line, one newline when
    /// it ends with a single newline, two otherwise.
    nonisolated static func appendSeparator(
        for existingContents: String,
        lineEnding: String = newline
    ) -> String {
        guard !existingContents.isEmpty else {
            return ""
        }

        let trailingNewlines = existingContents.reversed().prefix(while: { $0 == "\n" }).count
        if trailingNewlines >= 2 {
            return ""
        }

        if trailingNewlines == 1 {
            return lineEnding
        }

        return lineEnding + lineEnding
    }

    nonisolated static func preferredLineEnding(for contents: String) -> String {
        if contents.contains("\r\n") {
            return "\r\n"
        }

        if contents.contains("\r") {
            return "\r"
        }

        return newline
    }

    nonisolated private static func normalizeLineEndings(in text: String, to lineEnding: String) -> String {
        text.replacing("\r\n", with: "\n")
            .replacing("\r", with: "\n")
            .replacing("\n", with: lineEnding)
    }
}
