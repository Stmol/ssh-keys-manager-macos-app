import Foundation

struct SSHKeyScanOptions: Sendable, Equatable {
    var includesSubfolders: Bool
    var scope: SSHSubfolderScope
    var selectedSubfolders: [String]

    nonisolated static let `default` = SSHKeyScanOptions(
        includesSubfolders: false,
        scope: .default,
        selectedSubfolders: []
    )

    nonisolated init(
        includesSubfolders: Bool,
        scope: SSHSubfolderScope,
        selectedSubfolders: [String]
    ) {
        self.includesSubfolders = includesSubfolders
        self.scope = scope
        self.selectedSubfolders = selectedSubfolders
    }
}
