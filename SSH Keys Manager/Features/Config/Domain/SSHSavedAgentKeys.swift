import Foundation

/// What one save added to the SSH directory, so a failed save can undo it.
nonisolated struct SSHSavedAgentKeys: Sendable {
    /// Identifies the created file, even if another one takes its name later.
    struct FileID: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t
    }

    var directoryPath = ""
    var didCreateFolder = false
    var files: [String: FileID] = [:]
}
