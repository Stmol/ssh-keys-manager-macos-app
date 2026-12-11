import Foundation

enum SSHSubfolderScope: String, CaseIterable, Identifiable, Sendable {
    case allSubfolders
    case selectedFolders

    nonisolated static let `default`: Self = .allSubfolders

    nonisolated var id: Self { self }

    nonisolated var title: String {
        switch self {
        case .allSubfolders:
            "All subfolders"
        case .selectedFolders:
            "Selected folders"
        }
    }
}
