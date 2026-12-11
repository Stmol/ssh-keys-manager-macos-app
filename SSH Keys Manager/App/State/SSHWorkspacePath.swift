import Foundation

enum SSHWorkspacePath {
    nonisolated static var defaultDirectoryPath: String {
        normalizeDirectoryPath("~/.ssh")
    }

    nonisolated static func normalizeDirectoryPath(_ path: String) -> String {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let inputPath = trimmedPath.isEmpty ? "~/.ssh" : trimmedPath
        let expandedPath = (inputPath as NSString).expandingTildeInPath
        let normalizedPath = URL(fileURLWithPath: expandedPath, isDirectory: true)
            .standardizedFileURL
            .path

        guard normalizedPath.count > 1, normalizedPath.hasSuffix("/") else {
            return normalizedPath
        }

        return String(normalizedPath.dropLast())
    }

    nonisolated static func displayPath(for directoryPath: String) -> String {
        let normalizedPath = normalizeDirectoryPath(directoryPath)
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path

        if normalizedPath == homePath {
            return "~"
        }

        if normalizedPath.hasPrefix(homePath + "/") {
            return "~" + normalizedPath.dropFirst(homePath.count)
        }

        return normalizedPath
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
