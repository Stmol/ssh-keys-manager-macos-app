import Foundation

protocol SSHWorkspaceValidating {
    func validate(directoryPath: String) throws -> String
}
