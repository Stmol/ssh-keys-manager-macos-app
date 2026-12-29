import Foundation

enum ExternalToolPath {
    nonisolated static func normalizeExecutablePath(_ path: String, defaultPath: String) -> String {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let inputPath = trimmedPath.isEmpty ? defaultPath : trimmedPath
        let expandedPath = (inputPath as NSString).expandingTildeInPath
        return URL(filePath: expandedPath, directoryHint: .notDirectory)
            .standardizedFileURL
            .path
    }

    nonisolated static func displayPath(for path: String) -> String {
        let normalizedPath = normalizeExecutablePath(path, defaultPath: path)
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path

        if normalizedPath == homePath {
            return "~"
        }

        if normalizedPath.hasPrefix(homePath + "/") {
            return "~" + normalizedPath.dropFirst(homePath.count)
        }

        return normalizedPath
    }
}
