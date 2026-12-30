import Darwin
import Foundation

enum SSHWorkspacePath {
    nonisolated static var defaultDirectoryPath: String {
        normalizeDirectoryPath("~/.ssh")
    }

    nonisolated static func normalizeDirectoryPath(_ path: String) -> String {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let inputPath = trimmedPath.isEmpty ? "~/.ssh" : trimmedPath
        let expandedPath = (inputPath as NSString).expandingTildeInPath
        let normalizedPath = URL(filePath: expandedPath, directoryHint: .isDirectory)
            .standardizedFileURL
            .path

        guard normalizedPath.count > 1, normalizedPath.hasSuffix("/") else {
            return normalizedPath
        }

        return String(normalizedPath.dropLast())
    }

    // Directory enumeration may use the physical home path (/private/tmp
    // instead of /tmp). Resolve the home once, never the already renamed key.
    nonisolated static func homePaths(for home: String) -> [String] {
        guard !home.isEmpty else { return [] }
        guard let resolved = realpath(home, nil) else { return [home] }
        defer { free(resolved) }
        let physical = FileManager.default.string(withFileSystemRepresentation: resolved, length: strlen(resolved))
        return physical == home ? [home] : [home, physical]
    }

    nonisolated static func abbreviate(_ path: String, homePaths: [String]) -> String {
        guard let home = homePaths.first(where: { path == $0 || path.hasPrefix($0 + "/") }) else {
            return path
        }
        return "~" + path.dropFirst(home.count)
    }

    /// OpenSSH rejects the whole config when a path with spaces is not quoted.
    nonisolated static func configValue(for path: String) -> String {
        path.contains(where: \.isWhitespace) ? "\"\(path)\"" : path
    }

    nonisolated static func displayPath(for directoryPath: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return abbreviate(normalizeDirectoryPath(directoryPath), homePaths: [home])
    }

    nonisolated static func configDisplayPath(for directoryPath: String) -> String {
        let displayedDirectoryPath = displayPath(for: directoryPath)
        return displayedDirectoryPath == "/" ? "/config" : "\(displayedDirectoryPath)/config"
    }

    nonisolated static func configFilePath(for directoryPath: String) -> String {
        let normalizedDirectoryPath = normalizeDirectoryPath(directoryPath)
        return normalizedDirectoryPath == "/" ? "/config" : "\(normalizedDirectoryPath)/config"
    }
}
