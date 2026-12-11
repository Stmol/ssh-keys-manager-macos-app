import Foundation

struct SSHWorkspaceValidator: SSHWorkspaceValidating {
    nonisolated(unsafe) private let fileManager: FileManager

    nonisolated init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    nonisolated func validate(directoryPath: String) throws -> String {
        let normalizedPath = SSHWorkspacePath.normalizeDirectoryPath(directoryPath)
        let displayedPath = SSHWorkspacePath.displayPath(for: normalizedPath)
        var isDirectory: ObjCBool = false

        guard fileManager.fileExists(atPath: normalizedPath, isDirectory: &isDirectory) else {
            throw SSHWorkspaceDirectoryError.directoryMissing(displayedPath)
        }

        guard isDirectory.boolValue else {
            throw SSHWorkspaceDirectoryError.notDirectory(displayedPath)
        }

        guard fileManager.isReadableFile(atPath: normalizedPath) else {
            throw SSHWorkspaceDirectoryError.unreadable(displayedPath)
        }

        do {
            _ = try fileManager.contentsOfDirectory(atPath: normalizedPath)
        } catch {
            throw SSHWorkspaceDirectoryError.unreadable(displayedPath)
        }

        return normalizedPath
    }
}
