import Foundation

enum SSHConfigHostPropertyIndentation: Int, CaseIterable, Identifiable, Sendable {
    case twoSpaces = 2
    case fourSpaces = 4

    nonisolated static let `default`: Self = .fourSpaces

    nonisolated var id: Self { self }

    nonisolated var title: String {
        switch self {
        case .twoSpaces:
            "2 spaces"
        case .fourSpaces:
            "4 spaces"
        }
    }

    nonisolated var value: String {
        String(repeating: " ", count: rawValue)
    }
}
