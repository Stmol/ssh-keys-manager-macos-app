import Foundation

enum SSHConfigBackupLimit {
    nonisolated static let minimum = 0
    nonisolated static let maximum = 5
    nonisolated static let `default` = 0

    nonisolated static func clamped(_ limit: Int) -> Int {
        min(max(limit, minimum), maximum)
    }
}
