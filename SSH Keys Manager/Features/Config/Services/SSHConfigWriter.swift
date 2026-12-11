import Foundation

enum SSHConfigWriterError: LocalizedError, Equatable, Sendable {
    case emptyHost
    case invalidHost
    case invalidPropertyName(String)
    case invalidPropertyValue(String)
    case hostBlockNotFound

    var errorDescription: String? {
        switch self {
        case .emptyHost:
            return "Host alias is required."
        case .invalidHost:
            return "Host alias cannot contain line breaks."
        case .invalidPropertyName(let name):
            return "\(name) is not a valid SSH config property name."
        case .invalidPropertyValue(let name):
            return "\(name) value cannot contain line breaks."
        case .hostBlockNotFound:
            return "The selected Host block could not be found in SSH config."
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
                fileURLWithPath: (directoryPath as NSString).expandingTildeInPath,
                isDirectory: true
            )
        }

        try apply(
            mutation,
            in: directoryURL.appendingPathComponent("config"),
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
        let existingContents: String

        switch mutation {
        case .add:
            existingContents = (try? String(contentsOf: configURL, encoding: .utf8)) ?? ""
        case .update, .delete:
            existingContents = try String(contentsOf: configURL, encoding: .utf8)
        }

        let lineEnding = preferredLineEnding(for: existingContents)
        let snapshot = SSHConfigParser.parseDocument(existingContents, configPath: configURL.path)
        let updatedSnapshot = try snapshot.applying(
            mutation,
            configPath: configURL.path,
            lineEnding: lineEnding,
            propertyIndentation: propertyIndentation
        )
        let updatedContents = updatedSnapshot.renderedContents(
            normalizingHostIndentation: true,
            propertyIndent: propertyIndentation.value
        )

        try createBackupIfNeeded(for: configURL, limit: backupLimit)
        try updatedContents.write(to: configURL, atomically: true, encoding: .utf8)
    }

    nonisolated static func appendHost(_ request: SSHConfigHostSaveRequest, toDirectory directoryPath: String) throws {
        try apply(.add(request), inDirectory: directoryPath)
    }

    nonisolated static func createEmptyConfig(inDirectory directoryPath: String) throws {
        let directoryURL = URL(
            fileURLWithPath: SSHWorkspacePath.normalizeDirectoryPath(directoryPath),
            isDirectory: true
        )
        let configURL = directoryURL.appendingPathComponent("config")

        guard !FileManager.default.fileExists(atPath: configURL.path) else {
            return
        }

        try "".write(to: configURL, atomically: true, encoding: .utf8)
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

    nonisolated static func renderedEntry(
        for request: SSHConfigHostSaveRequest,
        lineEnding: String = newline,
        propertyIndentation: SSHConfigHostPropertyIndentation = .default
    ) throws -> String {
        let host = request.trimmedHost

        guard !host.isEmpty else {
            throw SSHConfigWriterError.emptyHost
        }

        guard !host.contains(where: \.isNewline) else {
            throw SSHConfigWriterError.invalidHost
        }

        var lines = ["Host \(host)"]

        for property in request.writableProperties {
            let name = property.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = property.value.trimmingCharacters(in: .whitespacesAndNewlines)

            guard isValidPropertyName(name) else {
                throw SSHConfigWriterError.invalidPropertyName(name)
            }

            guard !value.contains(where: \.isNewline) else {
                throw SSHConfigWriterError.invalidPropertyValue(name)
            }

            lines.append("\(propertyIndentation.value)\(name) \(value)")
        }

        return lines.joined(separator: lineEnding) + lineEnding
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
        let directoryURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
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

        for index in stride(from: SSHConfigBackupLimit.maximum, to: clampedLimit, by: -1) {
            let excessBackupURL = backupURL(for: configURL, index: index)
            if fileManager.fileExists(atPath: excessBackupURL.path) {
                try fileManager.removeItem(at: excessBackupURL)
            }
        }

        let oldestBackupURL = backupURL(for: configURL, index: clampedLimit)
        if fileManager.fileExists(atPath: oldestBackupURL.path) {
            try fileManager.removeItem(at: oldestBackupURL)
        }

        guard clampedLimit > 1 else {
            try fileManager.copyItem(at: configURL, to: oldestBackupURL)
            return
        }

        for index in stride(from: clampedLimit - 1, through: 1, by: -1) {
            let sourceURL = backupURL(for: configURL, index: index)
            guard fileManager.fileExists(atPath: sourceURL.path) else {
                continue
            }

            let destinationURL = backupURL(for: configURL, index: index + 1)
            try fileManager.moveItem(at: sourceURL, to: destinationURL)
        }

        try fileManager.copyItem(at: configURL, to: backupURL(for: configURL, index: 1))
    }

    nonisolated private static func backupURL(for configURL: URL, index: Int) -> URL {
        configURL.deletingLastPathComponent()
            .appendingPathComponent("\(configURL.lastPathComponent).backup.\(index)")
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
