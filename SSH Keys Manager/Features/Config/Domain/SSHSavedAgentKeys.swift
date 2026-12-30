import Foundation

/// What one save added to the SSH directory, so a failed save can undo it.
nonisolated struct SSHSavedAgentKeys: Sendable {
    /// Identifies the created file, even if another one takes its name later.
    struct FileID: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t

        init(_ status: stat) {
            device = status.st_dev
            inode = status.st_ino
        }
    }

    struct File: Equatable, Sendable {
        let id: FileID
        let contents: Data
    }

    var directoryPath = ""
    var folderID: FileID?
    var didCreateFolder = false
    var files: [String: File] = [:]
}
