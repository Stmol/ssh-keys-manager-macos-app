import Foundation

enum ExternalTool: String, CaseIterable, Identifiable, Sendable {
    case sshKeygen

    nonisolated var id: Self { self }

    nonisolated var displayName: String {
        switch self {
        case .sshKeygen:
            "ssh-keygen"
        }
    }

    nonisolated var defaultPath: String {
        switch self {
        case .sshKeygen:
            "/usr/bin/ssh-keygen"
        }
    }
}
