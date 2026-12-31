import Foundation

struct SSHConfigDocument: Equatable {
    private let configURL: URL
    private let fileURL: URL
    private let originalData: Data
    private let lineEnding: String
    private var snapshot: SSHConfigDocumentSnapshot

    nonisolated var entries: [SSHConfigEntry] {
        snapshot.entries
    }

    /// Global options precede every Host. Keep them out of the editable host list.
    nonisolated var agentContext: [SSHConfigEntry] {
        guard case .text(let prefix) = snapshot.segments.first else { return entries }
        var defaults: [SSHConfigField] = []
        for line in SSHConfigLineRecord.split(prefix) {
            guard let directive = SSHConfigDirective(line.content) else { continue }
            if directive.key == "match" { break }
            guard ["identityagent", "forwardagent", "pkcs11provider"].contains(directive.key) else { continue }
            defaults.append(SSHConfigField(
                id: "global-\(line.number)", name: directive.name,
                value: directive.value, normalizedName: directive.key
            ))
        }
        guard !defaults.isEmpty else { return entries }
        return [SSHConfigEntry(id: "global", host: "*", fields: defaults)] + entries
    }

    nonisolated static func load(fromDirectory directoryPath: String) throws -> Self {
        let configURL = sshConfigURL(for: directoryPath)
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw SSHConfigLoadError.fileMissing(path: SSHWorkspacePath.configDisplayPath(for: directoryPath))
        }

        return try load(from: configURL)
    }

    nonisolated static func loadIfPresent(fromDirectory directoryPath: String) throws -> Self? {
        let configURL = sshConfigURL(for: directoryPath)
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            return nil
        }

        return try load(from: configURL)
    }

    nonisolated static func loadOrCreateForMutation(
        _ mutation: SSHConfigMutation,
        fromDirectory directoryPath: String
    ) throws -> Self {
        switch mutation {
        case .add:
            try createEmptyIfMissing(inDirectory: directoryPath)
            return try load(fromDirectory: directoryPath)
        case .update, .delete:
            return try load(fromDirectory: directoryPath)
        }
    }

    nonisolated static func createEmptyIfMissing(inDirectory directoryPath: String) throws {
        try SSHConfigWriter.createEmptyConfig(inDirectory: directoryPath)
    }

    nonisolated mutating func applyHostMutation(
        _ mutation: SSHConfigMutation,
        propertyIndentation: SSHConfigHostPropertyIndentation
    ) throws {
        snapshot = try snapshot.applying(
            mutation,
            configPath: fileURL.path,
            lineEnding: lineEnding,
            propertyIndentation: propertyIndentation
        )
    }

    nonisolated mutating func renameIdentityFileReferences(
        _ replacements: [String: String],
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> Bool {
        guard !replacements.isEmpty else { return false }

        let homePaths = SSHWorkspacePath.homePaths(for: homeDirectoryPath)
        var expanded = replacements
        for (oldPath, newPath) in replacements {
            let alias = SSHWorkspacePath.abbreviate(oldPath, homePaths: homePaths)
            if alias != oldPath {
                expanded[alias] = SSHWorkspacePath.abbreviate(newPath, homePaths: homePaths)
            }
        }

        let originalContents = snapshot.renderedContents()
        let updatedContents = Self.updatedSSHConfigContents(originalContents, replacements: expanded)

        guard updatedContents != originalContents else { return false }

        snapshot = SSHConfigParser.parseDocument(updatedContents, configPath: fileURL.path)
        return true
    }

    nonisolated func write(
        propertyIndentation: SSHConfigHostPropertyIndentation,
        backupLimit: Int
    ) throws {
        let updatedContents = snapshot.renderedContents(
            normalizingHostIndentation: true,
            propertyIndent: propertyIndentation.value
        )
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordinationError) { url in
            do {
                try validateOriginal(at: url)
                if backupLimit > 0 {
                    try SSHConfigWriter.createBackupIfNeeded(for: configURL, limit: backupLimit)
                    // Shell tools may not participate in file coordination.
                    try validateOriginal(at: url)
                }
                try updatedContents.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                writeError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }
    }

    nonisolated private func validateOriginal(at url: URL) throws {
        guard url.standardizedFileURL == fileURL.standardizedFileURL,
              try Self.existingFile(at: configURL) == fileURL,
              try Data(contentsOf: fileURL) == originalData else {
            throw SSHConfigWriterError.hostBlockNotFound
        }
    }

    // Keep the workspace path for backup names. Read and atomically replace
    // the same regular file so saving cannot replace the link itself.
    nonisolated static func existingFile(at configURL: URL) throws -> URL {
        let fileURL = configURL.resolvingSymlinksInPath()
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CocoaError(.fileWriteFileExists)
        }
        return fileURL
    }

    nonisolated static func load(from configURL: URL) throws -> Self {
        let fileURL = try existingFile(at: configURL)
        let data = try Data(contentsOf: fileURL)
        guard let contents = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return Self(
            configURL: configURL,
            fileURL: fileURL,
            originalData: data,
            lineEnding: SSHConfigWriter.preferredLineEnding(for: contents),
            snapshot: SSHConfigParser.parseDocument(contents, configPath: fileURL.path)
        )
    }

    nonisolated private static func sshConfigURL(for directoryPath: String) -> URL {
        URL(filePath: SSHWorkspacePath.normalizeDirectoryPath(directoryPath), directoryHint: .isDirectory)
            .appending(path: "config")
    }

    nonisolated private static func updatedSSHConfigContents(
        _ contents: String,
        replacements: [String: String]
    ) -> String {
        contents
            .components(separatedBy: "\n")
            .map { updatedSSHConfigLine($0, replacements: replacements) }
            .joined(separator: "\n")
    }

    nonisolated private static func updatedSSHConfigLine(
        _ line: String,
        replacements: [String: String]
    ) -> String {
        let lineEnding = line.hasSuffix("\r") ? "\r" : ""
        let contentLine = lineEnding.isEmpty ? line : String(line.dropLast())
        let leadingWhitespace = contentLine.prefix { $0 == " " || $0 == "\t" }
        let remainder = contentLine.dropFirst(leadingWhitespace.count)
        let keyword = "IdentityFile"

        guard remainder.lowercased().hasPrefix(keyword.lowercased()) else {
            return line
        }

        let afterKeyword = remainder.dropFirst(keyword.count)
        guard let valueAndSuffix = SSHConfigDirective.argument(afterKeyword: afterKeyword),
              let parsedValue = sshConfigValue(in: valueAndSuffix) else {
            return line
        }

        guard let path = parsedValue.literalFilePath, let replacement = replacements[path] else {
            return line
        }

        let updatedValue = SSHConfigDirective.identityFileArgument(replacement, preserving: parsedValue.quote)

        return "\(contentLine[..<valueAndSuffix.startIndex])\(updatedValue)\(parsedValue.suffix)\(lineEnding)"
    }

    /// OpenSSH's argv_split treats # as a comment only between arguments.
    /// Quoted and unquoted fragments may form a single argument.
    nonisolated static func sshConfigValue(in valueAndSuffix: Substring) -> SSHConfigValue? {
        guard let first = valueAndSuffix.first, first != "#" else { return nil }
        var rest = valueAndSuffix
        var value = ""
        var quote: Character?
        while let character = rest.first {
            if quote == nil, character == " " || character == "\t" { break }
            rest.removeFirst()
            if character == "\\", let next = rest.first,
               next == "\\" || next == "'" || next == "\"" || (quote == nil && next == " ") {
                value.append(rest.removeFirst())
            } else if character == quote {
                quote = nil
            } else if quote == nil, character == "'" || character == "\"" {
                quote = character
            } else {
                value.append(character)
            }
        }

        // Never match or rewrite a partial path from an unfinished or multi-argument row.
        let trailing = rest.drop { $0 == " " || $0 == "\t" }
        guard quote == nil, !value.isEmpty, trailing.isEmpty || trailing.first == "#" else { return nil }
        let originalQuote = first == "\"" || first == "'" ? first : nil
        return SSHConfigValue(value: value, quote: originalQuote, suffix: String(rest))
    }
}

struct SSHConfigValue {
    let value: String
    let quote: Character?
    let suffix: String

    /// Neither the OpenSSH sentinel "none" nor a dynamic template names a specific file.
    nonisolated var literalFilePath: String? {
        guard value.lowercased() != "none", !value.contains("${"),
              !value.replacing("%%", with: "").contains("%") else { return nil }
        return value.replacing("%%", with: "%")
    }
}
