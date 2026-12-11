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

enum ExternalToolStatus: Sendable {
    case available(String)
    case missing(String)
    case notExecutable(String)
    case invalidBinary(String)

    nonisolated var path: String {
        switch self {
        case .available(let path), .missing(let path), .notExecutable(let path), .invalidBinary(let path):
            path
        }
    }

    nonisolated var isAvailable: Bool {
        if case .available = self {
            return true
        }

        return false
    }

    nonisolated var title: String {
        switch self {
        case .available:
            "Found"
        case .missing:
            "Missing"
        case .notExecutable:
            "Not executable"
        case .invalidBinary:
            "Invalid binary"
        }
    }

    nonisolated var warningMessage: String? {
        switch self {
        case .available:
            nil
        case .missing(let path):
            "ssh-keygen was not found at \(ExternalToolPath.displayPath(for: path)). Choose the binary in Settings to enable key generation and passphrase changes."
        case .notExecutable(let path):
            "ssh-keygen at \(ExternalToolPath.displayPath(for: path)) is not executable. Choose a valid binary in Settings."
        case .invalidBinary(let path):
            "The file at \(ExternalToolPath.displayPath(for: path)) does not behave like ssh-keygen. Choose the real ssh-keygen binary in Settings."
        }
    }
}

enum ExternalToolPath {
    nonisolated static func normalizeExecutablePath(_ path: String, defaultPath: String) -> String {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let inputPath = trimmedPath.isEmpty ? defaultPath : trimmedPath
        let expandedPath = (inputPath as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expandedPath, isDirectory: false)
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

struct ExternalToolValidator: Sendable {
    nonisolated(unsafe) private let fileManager: FileManager

    nonisolated init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    /// Full tool status including the functional subprocess probe (two
    /// ssh-keygen invocations with 5s timeouts each). Async so callers
    /// never hold the main thread — app init uses `quickStatus` and
    /// refines through this asynchronously.
    nonisolated func status(for tool: ExternalTool, path: String) async -> ExternalToolStatus {
        let quick = quickStatus(for: tool, path: path)
        guard quick.isAvailable else {
            return quick
        }

        guard await probeSSHKeygenBinary(at: quick.path) else {
            return .invalidBinary(quick.path)
        }

        return quick
    }

    /// Cheap status without the subprocess probe: path normalization,
    /// existence, and executability only. An existing executable
    /// optimistically reports `.available` until the probed `status`
    /// corrects it (an existing executable that is not real ssh-keygen
    /// reads as Found until the async probe downgrades it).
    nonisolated func quickStatus(for tool: ExternalTool, path: String) -> ExternalToolStatus {
        let normalizedPath = ExternalToolPath.normalizeExecutablePath(path, defaultPath: tool.defaultPath)
        var isDirectory: ObjCBool = false

        guard fileManager.fileExists(atPath: normalizedPath, isDirectory: &isDirectory) else {
            return .missing(normalizedPath)
        }

        guard !isDirectory.boolValue, fileManager.isExecutableFile(atPath: normalizedPath) else {
            return .notExecutable(normalizedPath)
        }

        return .available(normalizedPath)
    }

    nonisolated private func probeSSHKeygenBinary(at path: String) async -> Bool {
        let executableURL = URL(fileURLWithPath: path)

        do {
            let helpResult = try await ProcessRunner.run(
                executableURL: executableURL,
                arguments: ["-?"],
                timeout: 5
            )

            guard isValidSSHKeygenHelpOutput(helpResult.combinedOutput) else {
                return false
            }

            // macOS ssh-keygen does not support the OpenSSH `-Q protocol -t ssh` probe shape.
            let functionalResult = try await ProcessRunner.run(
                executableURL: executableURL,
                arguments: ["-l", "-f", "/dev/null"],
                timeout: 5
            )

            return isValidSSHKeygenPublicKeyFailure(functionalResult)
        } catch {
            return false
        }
    }

    nonisolated private func isValidSSHKeygenHelpOutput(_ output: String) -> Bool {
        let lowercasedOutput = output.lowercased()
        let requiredSignatures = [
            "usage: ssh-keygen",
            "ed25519",
            "ecdsa",
            "rsa",
            "[-t"
        ]
        let optionFlags = ["-f", "-N", "-p", "-y", "-l", "-B", "-F", "-R", "-Y"]
        let matchedOptionFlagCount = optionFlags.filter { output.contains($0) }.count

        return requiredSignatures.allSatisfy { lowercasedOutput.contains($0) }
            && matchedOptionFlagCount >= 3
    }

    nonisolated private func isValidSSHKeygenPublicKeyFailure(_ result: ProcessRunner.Result) -> Bool {
        let output = result.combinedOutput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        return result.terminationStatus != 0
            && output.contains("/dev/null")
            && output.contains("not a public key file")
    }
}

private extension ProcessRunner.Result {
    nonisolated var combinedOutput: String {
        [standardOutput, standardError]
                .joined(separator: "\n")
    }
}
